# Remplaçant de Hermeto écrit en Go : cadrage à sec

**Statut** : évaluation seulement. Faisable n'est pas adopté. **Aucune ligne de code** avant que le propriétaire ait validé ce cadrage. **Aucune recommandation** : les choix sont listés, le propriétaire les tranche. Aucune heure n'est estimée.

**Rédaction** : commencée à 2026-12-03T23:07:39Z (`date -u`), sur la branche de session `claude/hermeto-go-replacement-eval-959d59`, placée sur `claude/argo-l3` en `32bfd4a7` (la branche de session n'avait aucun commit propre). `claude/argo-l3` peut la reprendre par avance rapide. Rien n'est poussé.

**Décision liée** : [ADR 0009](../../../docs/adr/0009-remplacant-hermeto-go.md), **Accepté le 2026-12-23** (Proposé à la rédaction de ce cadrage), qui pose la question du gel de `fermer.py`.

**Prédictions** : écrites avant toute mesure, dans [predictions.md](predictions.md), commitées à part.

**Sources lues** (toutes dans [`../fermetures/README.md`](../fermetures/README.md), sauf mention) :
- décisions du 27/11 (l. 2372 à 2382) : exigence, critère, gel ;
- tableau des candidats (l. 2643 à 2782) ; Hermeto aux mêmes critères (l. 2938 à 3049) ; chiffrage « Hermeto + contrôles » (l. 3051 à 3205) ; Nix sur la même grille (l. 3207 à 3322) ;
- test2, six témoins, restes et témoin `generic` (l. 3526 à 5888) ;
- synthèse du 01/12 (l. 5889 à 5965) et cases N (l. 5966 à 6150) ;
- bornes des cases N et bornes restantes, passes 1 à 11 (l. 6151 à 9937) ;
- `fermer.py` et `verrous/` au code gelé `2c396824` (empreinte recalculée le 03/12 sur les huit fichiers, dans l'ordre de la tâche `tache/fermer-gomod.yaml`, l. 94 : égale) ;
- dépôts des bibliothèques Go, par `gh api`, en lecture seule (section 7).

## 1. La demande, et trois contraintes déjà écrites

**But du propriétaire** : un outil en Go qui
1. récupère les dépendances hors réseau, à partir des verrous, avec un contrôle d'intégrité paquet par paquet contre le verrou, sans empreinte prise au premier téléchargement ;
2. produit des SBOM CycloneDX avec l'arbre complet (dépendances directes et indirectes) et les licences ;
3. couvre au moins ce que fait Hermeto (gomod, npm, pnpm, yarn 1 et 4, cargo, pip, uv, bundler, maven, generic, rpm), avec de bons SBOM.

**Contrainte A : le critère du 27/11.** « ça vaut le coup si on sait reprendre un projet ou des briques open source, si c'est pour au final réécrire hermeto... » (l. 2377). Sa conséquence écrite : `fermer.py` n'est plus étendu (l. 2378). La lettre du gel vise `fermer.py`, qu'un outil en Go n'étend pas. Sa raison, le critère, vise toute réécriture. C'est le sujet de l'ADR 0009.

**Contrainte B : les buts 1 et 3 se contredisent en partie.** Hermeto accepte avec un simple avertissement une entrée sans empreinte : npm, pnpm, uv, bundler, et pip sans `--hash` (échelle b, l. 2986 à 3005). Le mode `STRICT` ne rend fatale aucune de ces absences (l. 3201). Un outil qui refuse toute entrée sans empreinte refusera donc des projets que Hermeto passe. Le contrôle K2, qui refuse un composant marqué `missing_hash:in_file`, aurait refusé 2 SBOM gomod, 1 npm, 1 pip et 2 uv du corpus (l. 3136).

**Lecture de travail de ce cadrage, à confirmer par le propriétaire** (section 8) : « couvrir au moins Hermeto » veut dire **lire les mêmes types et les mêmes formats de verrou**, pas accepter les mêmes projets. Les versions de verrou qu'accepte Hermeto ne sont pas relevées ici (prédiction P16). Ce qu'un verrou ne porte pas est listé par type (section 3). Pour chaque cas, la politique revient au propriétaire : refus, ou complément relu. `fermer.py` a déjà un complément relu (`f.json`, `fermer.py` l. 245 à 247 et 856 à 878). Son option `--proposer` (l. 1101 à 1125) relève les empreintes publiées par les registres : c'est elle-même un premier relevé, son docstring le dit (« Confiance au premier relevé »).

**rpm : deux lectures, une question.** La décision « Oui, elles comptent » (27/11, l. 2814 à 2818) dispense le remplaçant de porter deb et rpm : les chaînes de la 05 et de la 06 les prennent en charge. La liste du but 3 nomme rpm.
- Lecture 1 : rpm est cité comme type de Hermeto, la décision du 27/11 tient. Le remplaçant ne le récupère pas ; seule la moitié SBOM pourrait le décrire.
- Lecture 2 : la demande révise la décision du 27/11. Le remplaçant lit aussi `rpms.lock.yaml`.

Ce cadrage décrit les deux, sans choisir.

**Contrainte C : Nix.** La position provisoire du propriétaire tient : nixpkgs pour base, au plus nos recettes pour les logiciels livrés.
- **Nix comme récupérateur** (la voie de la synthèse du 01/12) n'est pas une option de ce cadrage ni de l'ADR 0009. Il reste jugé dans le [README des fermetures](../fermetures/README.md) et sur la branche Nix.
- **L'outil en Go ne touche pas cette position**, sauf par la provenance de sa chaîne d'outils et des générateurs de la moitié S (go, node et npm, pnpm, yarn, cargo, JDK et Maven, Python, Ruby). Dans les témoins du 30/11, ils venaient de nixpkgs (par exemple node 24.22.3 et npm 11.19.1, l. 4099).
- **S'ils viennent de nixpkgs**, le constat M2 s'applique : les identifiants de `curlOptsList` partent aussi aux miroirs par empreinte (l. 5113 et 5114). DC1 aussi : le netrc du démon part vers un miroir que seul le réglage du démon nomme (l. 5798 et 5818). La parade `hashedMirrors = []` est mesurée le 03/12 (essais HM, banc hors git `~/.cache/supply-chain-argo-l3/mesure-hashedmirrors/`, non consigné dans le dépôt) ; ce n'est pas le défaut.
- La provenance revient au propriétaire (section 8).

## 2. Deux moitiés, à ne pas confondre

| Moitié | Ce qu'elle fait | Ce qui existe déjà | Rapport au critère du 27/11 |
|---|---|---|---|
| **R : récupérer et contrôler** | lire le verrou, télécharger, contrôler chaque fichier contre le verrou, écrire la fermeture dans la forme que consomment la 05 et la 06 | Hermeto 0.64.0 (référence et repli, décision du 27/11, l. 2382) ; `fermer.py` gelé : 21 clés pour 19 lecteurs (`verrous/__init__.py`, l. 4 à 6 ; `au_dela.py`, l. 249), 177 refus tenus un à un (`mutations-11`) | **c'est la partie « réécrire Hermeto »** |
| **S : SBOM** | lancer le générateur de chaque écosystème dans l'environnement qu'il attend, vérifier que son SBOM n'est pas appauvri, sinon l'écrire depuis le verrou et les métadonnées des paquets | aucune pièce ; le README la dit commune à tout candidat : « La réécriture du SBOM serait la même brique autour de chaque candidat » (l. 2714) | brique autour de générateurs open source existants |

Les deux moitiés se décident à part. L'ADR 0009 le permet.

## 3. Types couverts et contrôles, face à Hermeto (moitié R)

Échelle b (l. 2986 à 2991) : **oui** = contrôle par dépendance et refus si l'empreinte manque ; **en partie** = avertissement seul si elle manque ; **N** = contrôle de l'outil lancé, non lu.

| Type | Verrou lu par Hermeto 0.64.0 | `fermer.py` gelé | Empreinte attendue par paquet | Ce que le verrou ne porte pas | b de Hermeto | Visé (à trancher) |
|---|---|---|---|---|---|---|
| `gomod` | `go.mod`, `go.sum` | oui (`autres.py`, l. 175 à 239) | h1 du zip et h1 du `go.mod` (`go.sum`) | un module absent de `go.sum` ; un dossier `vendor/` dans la source | N (go lancé, `GOSUMDB=sum.golang.org`) ; module absent : avertissement et marque au SBOM (l. 2995) | refus sans ligne `h1:`, quels que soient `GOSUMDB`, `GONOSUMDB`, `GOPRIVATE` ; `vendor/` comparé aux zips contrôlés, ou refusé (comme `fermer.py`, l. 1176 à 1261) |
| `npm` | `package-lock.json` | oui, v2 et v3 (`javascript.py`, l. 52) | `integrity` SRI | entrées git, `file:`, entrées sans `integrity` | en partie (l. 2996) | refus ou complément relu ; K1 de la 06 refuse déjà toute entrée hors registre ou sans sha512 (l. 3040) |
| `pnpm` | `pnpm-lock.yaml` | oui, v9.0 (`javascript.py`, l. 372) | `resolution.integrity` | entrées sans `integrity` (archive par URL, git) | en partie (l. 2997) | idem |
| yarn 1 | `yarn.lock` | oui (`javascript.py`, l. 95) | `integrity`, ou sha1 du fragment `#` | une entrée au seul sha1 : faible au sens de `fermer.py` (l. 53), complément exigé | N (yarn lancé, l. 2998) | idem |
| yarn 4 | `yarn.lock` (+ `missing-hashes`) | oui, `__metadata` 6 à 10 (l. 229) | `checksum` : sha512 **du zip fabriqué par yarn**, pas de l'archive du registre | les entrées sans checksum (45 `missing-hashes` sur Traefik, pris au premier téléchargement, l. 3607) | N (yarn lancé, `checksumBehavior = "throw"`, l. 2999) | **ouvert** : `fermer.py` vérifie l'archive contre le `dist.integrity` lu au registre à l'exécution (l. 658 à 669), une confiance au registre ; refaire le zip de yarn est N ; lancer yarn avec `throw` fait de lui le contrôleur |
| `cargo` | `Cargo.lock` | oui, v3 et v4 (`autres.py`, l. 82 et 98) | `checksum` sha256 du `.crate` | crates git, crates locales | N (`cargo vendor`, l. 3000) | refus ou complément relu (commit entier pour git, comme `fermer.py`) |
| `pip` | `requirements.txt` (+ `requirements-build.txt`) | oui (`python.py`) | `--hash` | lignes sans `--hash` ; dépendances de construction des sdists absentes du verrou | en partie (l. 3001) | refus ou complément relu |
| `x-uv` | `uv.lock` | oui, v1 (`python.py`, l. 138) | `hash` par sdist et par roue | entrées git et locales | en partie (l. 3002) | idem |
| `bundler` | `Gemfile.lock` | oui (`autres.py`, l. 42) | section `CHECKSUMS` | un verrou sans `CHECKSUMS` ; gems git | en partie (l. 3003) | idem |
| `x-maven` | `lockfile.json` (maven-lockfile) | oui, v1 et v2 (`autres.py`, l. 252) | `checksum` par artefact | les `.pom` (parents, BOM), téléchargés à part (R1, l. 3141) | en partie (l. 3004) | refus ou complément relu ; `fermer.py` exige déjà un complément pour les `.pom` dérivés |
| `generic` | `artifacts.lock.yaml` | oui, v1.0 à 2.0 (`autres.py`, l. 297) | `checksum` obligatoire | une version ou un PURL : le modèle de Hermeto les refuse (l. 2738) | oui (l. 3005) | même contrôle ; le format pourrait porter un PURL et une version (extension à trancher) |
| rpm | `rpms.lock.yaml` (l. 2669) | non | N (backend `rpm` non lu dans ce cadrage) | N | N | selon la lecture retenue (section 1) |

**Ce que la moitié R doit tenir, d'après les mesures** (bornes restantes, passes 2 à 11) :
- **Go** : une ligne absente de `go.sum`, sous `GOSUMDB=off`, `GONOSUMDB` ou `GOPRIVATE` avec `GONOPROXY=none`, laisse passer un contenu altéré (T1B, GN, GV ; l. 6741 à 6746, 7051 à 7054). L'outil ne doit lire aucun de ces réglages comme un droit à se passer du contrôle.
- **Go, `vendor/`** : go compare `modules.txt` à `go.mod`, jamais les contenus (l. 9000, 9071) ; un fichier modifié ou ajouté dans un `vendor/` resté cohérent avec `go.mod` est exécuté (GD1 à GD4C, GDP ; l. 9701, 9734 à 9736). D'où la comparaison aux zips contrôlés.
- **Go, réparation par `go get`** : sans base de sommes, il recopie le h1 du contenu altéré (GT1, GT3, GT4 ; l. 9003, 9382). L'outil n'écrit jamais `go.sum`.
- **Empreinte au premier téléchargement** : recopier un « got: » revient à croire le premier relevé (T1A, NV8 ; l. 6725, 7997). L'outil n'en accepte aucune hors du complément relu.
- **npm, entrée git** : le verrou n'a pas d'intégrité pour elle, et rien ne contrôle l'archive hors de l'empreinte unique de la sortie (NA1, NA21 ; l. 9008 à 9012, 9361).
- **npm, entrée du registre** : `prefetch-npm-deps` ne vérifie rien à la récupération ; seul `npm ci` arrête l'altération, à l'installation (l. 7585, 7719). L'outil contrôle à la récupération.

Ne sont **pas** des altérations acceptées, malgré leur place dans ces passes : PF0 (écart sur l'hôte de la base de sommes, l. 9694), PF1 (refus par go, l. 9695), PF2 (go accepte sous `GOSUMDB=off`, Nix refuse, l. 9696), NF1C (fichier ajouté non installé par npm, l. 9704 et 9715 à 9721).

**Classe 4** (code du projet exécuté pendant la récupération) : la moitié R n'exécute rien du projet et ne lance aucun gestionnaire de paquets, comme `fermer.py` (l. 8 et 9 ; `python3` seul, 0 connexion, corpus entier sous strace, l. 2731). Seule exception à trancher : yarn 4, si l'option « lancer yarn » est retenue.

**Forme de la fermeture** : celle que consomment la 05 et la 06, Go en `cache/download` et npm à plat (l. 2732, 2827 à 2831). `fermer.py` l'écrit déjà (`deps/gomod/pkg/mod/cache/download`, `npm/<nom-à-plat>.tgz`), mesuré chez ces consommateurs (T7, T11 à T14).

## 4. Sources de l'arbre et des licences, par type (moitié S)

**Licences** : seules les licences **déclarées** (métadonnées du paquet) entrent ici. Les licences **détectées** dans les fichiers relèvent de la brique 13b (ScanCode) et ne sont pas réécrites.

| Type | Générateur mesuré | Environnement qu'il exige (mesuré) | Hors réseau, mesuré | Repli écrit par l'outil : arêtes | Repli : licences déclarées |
|---|---|---|---|---|---|
| `gomod` | `cyclonedx-gomod` 1.12.0, mode `app` | `GOPROXY=file://` sur un `cache/download`, `-mod=mod`, `GOSUMDB=off`, `GOTOOLCHAIN=local`, `GOENV=off`, caches neufs, **un `.git`** (l. 3596, 5835 à 5837) | identique au passage en ligne : 368/368 composants, 2697/2697 arêtes ; échec franc (code 1) sans son entrée (l. 5868 à 5873) | les `require` des `go.mod` du cache (N : le graphe de go n'est pas une bibliothèque exportée, à lire) | Go n'en déclare pas : 361/368 sont **détectées** (go-license-detector), donc du ressort de la 13b. **Tant que la 13b est en attente (03/12), `gomod` n'a aucune licence** ; garder ou non celles de `cyclonedx-gomod` revient au propriétaire (section 8) |
| `npm` | `cyclonedx-npm` 7.0.1 | npm et un `node_modules` installé (l. 3790, 4099) | `--ignore-npm-errors` sans `node_modules` : **0 composant, code 0** (l. 4113) ; sous le crochet de Nix, 0 empreinte (l. 4340 à 4346) | `packages.*.dependencies` du verrou v2 et v3 (P5) | dans le scénario du témoin, le verrou seul n'en porte que 6, pour 77 nom@version (l. 4112 et 4117) : `package.json` de chaque archive contrôlée |
| `pnpm` | `pnpm sbom` (pnpm 11.27.0) | `node_modules` et le store de pnpm, `pnpm_config_pm_on_fail=ignore` (l. 4131 à 4137) | sans store : **0 licence, code 0** ; CycloneDX 1.7 par défaut (l. 4129, 4139) | `snapshots` du verrou v9 (P5) | `package.json` des archives |
| yarn 1 | rien dans l'organisation CycloneDX pour yarn 1 (l. 3830, 3932) ; `cdxgen` 13.7.0, hors de l'organisation (l. 3788) | `node_modules` | **0 licence hors réseau**, même avec `node_modules` (l. 4388 à 4396) | `dependencies` de chaque entrée du verrou | `package.json` des archives |
| yarn 4 | plugin `@cyclonedx/yarn-plugin-cyclonedx` 3.4.0 | yarn 4.19.0 et la sortie brute du récupérateur (661 zips) ; le cache après installation, comme celui de Hermeto, échoue (« Missing sources », l. 3627 à 3635) | identique au SBOM du propriétaire, **0 empreinte** (l. 3620 et suivantes) | `dependencies` du verrou berry | `package.json` des zips ou des archives |
| `cargo` | `cargo-cyclonedx` 0.5.10 | cargo, `CARGO_HOME` neuf, `config.toml` réécrit en chemin absolu (l. 4065, 4077) | identique ; échec franc sans entrée ; 41/92 pour la cible de l'hôte, 89/92 avec `--target all` (l. 4080 à 4088) | `dependencies` de `Cargo.lock` | `license` du `Cargo.toml` de chaque `.crate` |
| `pip` | `cyclonedx-py` 7.6.0 | `requirements` : le fichier seul ; `environment` : un environnement installé, en ligne (l. 4407 à 4413) | `requirements` : 0 licence, 0 arête ; `environment` vide : pip seul, code 0 | `Requires-Dist` des métadonnées, marqueurs évalués (N) | `License-Expression`, `License`, classifieurs (7 sur 11 n'en ont que des classifieurs, l. 4407 à 4413) |
| `x-uv` | `uv export --frozen --format cyclonedx1.5` (uv 0.13.9) | `--frozen` exigé (l. 4361 à 4366) | 0 licence ; 3/6 face à Hermeto | `dependencies` de `uv.lock` | métadonnées des roues et des sdists |
| `bundler` | `cyclonedx-ruby` 1.1.0 (2019) | le registre en ligne | **0 gem, code 0, sans avertissement** ; en ligne : 0 arête, CycloneDX 1.1 (l. 4162 à 4171) | indentation des `specs` de `Gemfile.lock` | `licenses` du `metadata.gz` de chaque `.gem` |
| `x-maven` | `cyclonedx-maven-plugin` 2.9.3 | le dépôt local de la dérivation qui télécharge et construit ; refuse `-o`, passe sous `unshare -rn` (l. 4198 à 4211) | identique octet pour octet ; 40/636 face à Hermeto ; il construit le projet (classe 4) | structure de `lockfile.json` (N) | `<licenses>` des POM, parents compris : les POM parents sont hors verrou (R1) |
| `generic` | aucun ; sbomnix sur une sortie Nix (l. 4598 à 4624) | — | 0 licence, PURL `pkg:nix` sans version | aucune arête : des fichiers isolés | posée dans le verrou, si le format est étendu |
| rpm | non mesuré (l. 5922) ; Hermeto écrit `pkg:rpm` sans `distro=` (l. 2709) | — | — | `Requires` des en-têtes (N) | balise `License` de l'en-tête rpm (N) |

**Faits transverses à tenir** (l. 4446 à 4463, 5924 à 5934) :
- **CycloneDX 1.6** : Grype 0.104.1 refuse le 1.7, défaut de `pnpm sbom`, `cyclonedx-npm` 7 et `cdxgen` 13.
- **Portée** : le générateur décrit le produit, Hermeto liste ce qu'il télécharge (Go 366 contre 410, cargo 41/92 pour l'hôte, Maven 40/636).
- **Empreintes** : absentes chez le plugin yarn 4 et pip en `environment` ; sur les références externes chez npm, pnpm, uv.

**Classe 4 dans la moitié S** (critère c, appliqué au générateur). La moitié R n'exécute rien du projet ; le générateur, lui, lance l'outil de l'écosystème sur le projet :
- `cyclonedx-maven-plugin` tourne dans une construction du projet (MV1, l. 4198) ;
- `cyclonedx-gomod` lance `go list` (l. 5873) ; `cargo-cyclonedx` lance `cargo metadata` (l. 4065) ; `cyclonedx-npm` lance `npm ls` (l. 3790) ;
- `pnpm sbom` lit la configuration du projet, et veut changer de pnpm d'après `packageManager` (l. 4131) ; le plugin yarn 4 tourne dans yarn.

Lancer le générateur réintroduit donc ce que la moitié R écarte. Le repli, écrit depuis le verrou et les métadonnées, ne lance rien. Le choix revient au propriétaire, type par type : générateur isolé (hors réseau, bac à sable), ou repli seul (section 8).

## 5. « Non appauvri » : définition opératoire

Le code de sortie d'un générateur ne prouve rien (section 4). Le SBOM final est jugé contre la fermeture contrôlée par la moitié R. Le générateur décrit le produit, qui est plus étroit que le récupéré (Go 366 contre 410, cargo 41/92, Maven 40/636), et il écrit aussi des composants qui ne sont pas récupérés : la racine et les paquets locaux ou d'espace de travail (Go : 368 composants pour 366 modules). Les règles portent donc sur l'**intersection** du récupéré et du produit :
1. **Composants** : le SBOM final est l'union. Tout fichier récupéré et contrôlé a son composant, même hors du produit, avec sa portée notée. Un composant du générateur qui n'est ni dans la fermeture, ni la racine, ni un paquet local nommé par le verrou, est un refus.
2. **Arêtes** : sur l'intersection, celles du générateur ; hors du produit, celles du repli, tirées du verrou pour les types qui portent un graphe (npm, pnpm, yarn 1 et 4, cargo, uv, bundler) ; pour Go, pip et Maven, le repli est N. Aucun plancher n'est posé sur le générateur face au verrou.
3. **Licences déclarées** : sur l'intersection, l'outil lit lui-même les métadonnées des paquets contrôlés, et le compte du générateur doit égaler le sien (pnpm sans store : 0 contre 9, refus). La règle ne s'applique pas à Go, qui ne déclare rien : ses licences détectées sont hors de cette moitié (section 4).
4. **Empreintes** : celles que la moitié R a contrôlées sont posées sur chaque composant, quoi qu'écrive le générateur.
5. **Format** : CycloneDX 1.6, PURL comparés à ceux du verrou.
6. **Trace** : `metadata` dit, par type, si l'arbre vient du générateur (nom, version) ou du repli.

## 6. Témoins prévus (conditionnels au dégel)

Le banc existant reste l'oracle pour tout candidat (décision du 27/11, l. 2379) : corpus de Hermeto 0.64.0 (66 SBOM attendus), cas hostiles, `comparer_fermetures.py`, consommation par la 05 et la 06.

**Positifs** :
- **P-corpus** : chaque scénario du corpus des types de la section 3 donne une fermeture égale à celle de `fermer.py` (`empreintes.py`, `comparer_fermetures.py`), aux types non couverts près.
- **P-Traefik** : `8fcaa7cd`, `gomod` et yarn 4 : SBOM aux comptes de test2 (368 composants et 2697 arêtes pour Go ; 661, 661, 1688 pour yarn 4) plus les composants récupérés hors du produit.
- **P-sample-app** : même fermeture que le passage 3 de `fermer.py` (`4d7cceff`, `a8921a2e`).
- **P-consommateurs** : la 05 et la 06 consomment la fermeture comme celle de Hermeto (analogues de T7, T11 à T14).
- **P-Grype** : Grype 0.104.1 lit chaque SBOM produit.
- **P-hors-réseau** : sous `unshare -rn`, 0 connexion relevée.

**Négatifs**, tirés des altérations réellement acceptées et des dégradations mesurées. Chacun attend un refus nommé, jamais un code 0 :
- **N-Go-1** (T1B, GN, GV) : ligne retirée de `go.sum`, zip altéré, sous chacun des trois réglages.
- **N-Go-2** (GD1, GD2, GD3, GD4C, GDP) : fichier modifié, puis fichier ajouté, dans un `vendor/` resté cohérent avec `go.mod`.
- **N-Go-3** (GT1) : le `go.sum` n'est jamais réécrit par l'outil.
- **N-npm-1** (NA1, NA21) : archive d'une entrée git altérée.
- **N-npm-2** : `integrity` fausse d'un caractère, refusée à la récupération.
- **N-yarn4** (YA2, YA4) : checksum faux dans le verrou, puis dans `missing-hashes`.
- **N-TOFU** (T1A, NV8) : une empreinte proposée par l'outil n'est jamais acceptée sans complément relu.
- **N-SBOM**, un par dégradation silencieuse : `node_modules` absent (npm), store absent (pnpm), registre coupé (`cyclonedx-ruby`), environnement vide (`cyclonedx-py`), 0 empreinte (plugin yarn 4), CycloneDX 1.7 en sortie.
- **N-mutations** : chaque refus du code neutralisé un à un fait échouer au moins un essai, comme `mutations.py` (177 sur 177).

## 7. Bibliothèques Go envisagées (relevé du 03/12, par `gh api`, lecture seule)

| Bibliothèque | Version | Licence | Usage envisagé | Vérifié |
|---|---|---|---|---|
| `golang.org/x/mod` | v0.43.0 (dernière étiquette) | BSD-3-Clause | `sumdb/dirhash` : `Hash1`, `HashDir`, `HashZip` (h1) ; `zip` ; `module` (chemins, échappement) ; `modfile` (`go.mod`) | paquets `zip`, `sumdb/dirhash` (et ses quatre fonctions), `sumdb/note`, `sumdb/tlog` présents ; `modfile` et `module` : N |
| `github.com/CycloneDX/cyclonedx-go` | v0.12.0 (22/08/2026) | Apache-2.0 | modèle et encodeur CycloneDX | `SpecVersion1_6` existe (`cyclonedx.go`, l. 1412) ; **le défaut est 1.7** (l. 135 à 138) ; `EncodeVersion` (`encode.go`, l. 72) permet d'écrire en 1.6 |
| `github.com/package-url/packageurl-go` | v0.1.7 (21/08/2026) | MIT | PURL | version et licence seules |
| Trivy, `pkg/dependency/parser` | v0.77.0 (01/12/2026) | Apache-2.0 | lecteurs de verrous : `nodejs` (bun, npm, packagejson, pnpm, yarn), `python` (packaging, pip, pipenv, poetry, pylock, pyproject, uv), `ruby` (bundler, gemspec), `rust` (binary, cargo), `java` (jar, pom), `golang` (binary, mod, sum) | dossiers seulement ; empreintes, arêtes, poids des dépendances : N (P11, P12, P14, P15) |
| osv-scalibr, `extractor/filesystem/language` | v0.5.4 (26/11/2026) | Apache-2.0 | idem | dossiers seulement : N (P13 à P15) |
| Syft, `syft/pkg/cataloger` | v1.57.2 (16/11/2026) | Apache-2.0 | idem ; Syft 1.38.0 est en service (scan) | dossiers seulement : N (P14, P15) |
| `cyclonedx-gomod` | v1.12.0 (22/08/2026) | Apache-2.0 | générateur Go, lancé comme binaire | mesuré en test2 (section 4) |
| lecteurs TOML et YAML stricts | — | — | `Cargo.lock`, `uv.lock`, `pnpm-lock.yaml`, `artifacts.lock.yaml` ; refus des ancres, alias et clés en double, comme `yaml_strict.py` | N |

**Hermeto** est sous GPL-3.0-only (l. 2727) : un outil à nous n'en reprend aucun code. Son corpus reste une donnée de banc, comme aujourd'hui.

## 8. Ce qui revient au propriétaire

1. **L'ADR 0009** : quelle option, pour quelle moitié.
2. **La lecture de « couvrir au moins Hermeto »** (section 1) : mêmes types et formats de verrou, ou mêmes projets acceptés.
3. **La lecture de rpm** (section 1).
4. **Ce que le verrou ne porte pas** (section 3, colonne 5) : refus, ou complément relu, type par type.
5. **yarn 4** : contrôle par le registre, par yarn lancé, ou zip refait.
6. **Générateur ou repli**, type par type (classe 4 dans la moitié S, section 4).
7. **Licences de Go** : garder celles que détecte `cyclonedx-gomod`, ou attendre la 13b (section 4).
8. **Provenance de la chaîne d'outils et des générateurs** : nixpkgs (avec la parade `hashedMirrors = []`), ou une autre source (section 1, contrainte C).
9. **Le motif du choix de Go** : il n'est pas écrit dans la demande. Ce cadrage ne le suppose pas.
10. **Le relevé à sec J1** (section suivante) : le lancer ou non.

## 9. Suite proposée, à sec : J1

Un relevé journalisé, en lecture seule, sans rien installer ni construire, sur le corpus local et le code des backends de la même archive (`~/.cache/supply-chain-argo-l3/hermeto`, archive contrôlée par `corpus.py`, rien d'exécuté), et sur les sources des bibliothèques à leur étiquette. Il répond aux prédictions de [predictions.md](predictions.md). Aucun code de l'outil n'est écrit en J1.

## Additif du 2026-12-03T23:25:15Z : le propriétaire précise le but

**Mots du propriétaire**, tels quels (deux messages du 03/12, après le cadrage) :

> « en fait je veux faire mieux que hermeto :
> * ne pas être bloquer sur les langages qu'ils ne sait pas gérer
> * générer les sbom avec les arretes, etc et préciser si c'est depenances de build, de tests, de run, etc et avoir les licences
>
> J'ai pensé au lagage go mais peut être que ce n'est pas le meilleur lagage pour cela »

> « l'idée est de pouvoir générer en SPDX ou CycloneDX mais je crois que SPDX offre de meilleurs résultats pour dire quels type d'arretes il s'agit ! »

**Ce que l'additif change dans ce cadrage**, sans réécrire les sections au-dessus :
- **But 3** : « au moins Hermeto » devient « mieux que Hermeto ». La lecture de « couvrir » (section 1) et la question 2 de la section 8 sont dépassées par cette précision.
- **Le langage est ouvert** : Go n'est plus posé. Le titre de ce cadrage et celui de l'ADR 0009 gardent « en Go » ; l'ADR porte un additif.
- **Nouvelle exigence : la portée de chaque arête** (build, test, run, etc.).
- **Deux formats de sortie** : SPDX et CycloneDX.
- **Le gel et le critère du 27/11** ne sont pas levés par cette précision. La question reste posée.

**« Ne pas être bloqué sur les langages »** a deux lectures :
- plus d'écosystèmes couverts : `fermer.py` lit déjà 9 formats hors de Hermeto (composer, conan, meson, cmake, sous-modules git, poetry, pipfile, gradle, nuget ; `au_dela.py`, l. 249) ;
- un repli quand l'écosystème est inconnu : un format `generic` qui porte PURL, version, licence et portée, ce que le modèle de Hermeto refuse (l. 2738).

Les deux rejoignent l'exigence de l'ADR 0007 (« n'importe quel projet dans n'importe quel langage », un prefetch par écosystème).

**Formats : ce qui est lu** (schémas téléchargés le 03/12 dans le dossier de travail de la session, hors du dépôt ; sha256 tronqués : CycloneDX 1.6 `18f57f748259`, 1.7 `73308edec3ab`, SPDX 2.3 `4126dc29f15e`) :

| Format | Où vit la portée | Valeurs | Lu, non mesuré |
|---|---|---|---|
| CycloneDX 1.6 et 1.7 | **sur le composant**, pas sur l'arête (`dependency` n'a que `ref`, `dependsOn`, `provides`) | `scope` : `required` (« required for runtime »), `optional`, `excluded` (« test and other non-runtime purposes ») ; build et test ne se distinguent pas. Taxonomie des propriétés : `cdx:npm:package:development`, `cdx:maven:package:test`, `cdx:poetry:group`, rien de générique | ce que Grype et la fusion de la 07a font d'un composant `excluded` : N |
| SPDX 2.3 (schéma `support/2.3`, titre « SPDX 2.3.1 ») | **sur la relation** | `DEPENDS_ON`, `DEPENDENCY_OF`, `BUILD_DEPENDENCY_OF`, `TEST_DEPENDENCY_OF`, `RUNTIME_DEPENDENCY_OF`, `DEV_DEPENDENCY_OF`, `OPTIONAL_DEPENDENCY_OF`, `PROVIDED_DEPENDENCY_OF`, `DEPENDENCY_MANIFEST_OF` | lecture par Grype 0.104.1 : N ; la sortie SPDX de Hermeto n'est pas mesurée (l. 2713) |
| SPDX 3.0.1 | **sur la relation** (`LifecycleScopedRelationship`, propriété `scope`) | `design`, `development`, `build`, `test`, `runtime`, `other` | Grype : demande de prise en charge de SPDX 3.0 ouverte (anchore/grype#2752, titre lu) |

**Bibliothèques des formats** (relevé du 03/12, `gh api`) : SPDX 3 n'est pas dans la version publiée de `spdx/tools-golang` (v0.5.7 du 12/01/2026 ; dossier `spdx/v3` absent à l'étiquette, présent sur `main`) ; `spdx/tools-python` v0.8.5 l'a en expérimental, écriture seule (README, l. 19 à 23) ; `cyclonedx-python-lib` v11.14.0 (30/11/2026) et `cyclonedx-go` v0.12.0 existent pour CycloneDX. Ces bibliothèques ne départagent pas les langages.

**Conséquence pour le modèle interne**, à confirmer : chaque arête porte sa portée, et chaque format reçoit ce qu'il sait exprimer. SPDX 2.3 et 3.0.1 gardent la portée par arête. CycloneDX la ramène au composant : un paquet de test pour une racine et d'exécution pour une autre ne s'y écrit pas sans perte.

**La portée n'est pas relevée** : quel fichier la porte pour chaque type (verrou, manifeste, ou outil à lancer) fait l'objet des prédictions P17 à P25, ajoutées avant J1. Deux faits mesurés la bornent déjà :
- `cyclonedx-gomod` en mode `mod -test` échoue hors réseau : 492 modules ne sont dans aucun cache (l. 3600). La portée « test » de Go peut demander une fermeture plus large que celle de Hermeto ;
- `cargo-cyclonedx` écarte les dépendances de développement (l. 5931).

Si la portée ne se lit qu'en lançant l'outil de l'écosystème, la classe 4 revient (section 4).

**Règle de choix du langage, proposée et à trancher** (le seuil N revient au propriétaire) : Go si un lecteur existant (osv-scalibr, Trivy ou Syft) rend, sans tirer tout son module, l'empreinte, les arêtes et la portée pour au moins N types de la section 3 ; sinon Python, par le dégel de `fermer.py` (option O4 de l'ADR 0009), seul candidat dont la moitié R est mesurée. Rust : aucune lecture faite.

**Qui lira la portée** : aucun scan en service ne lit le SBOM de la fermeture (l. 2714). Le consommateur visé oriente le format retenu en premier.

**Questions ajoutées pour le propriétaire** :
- le gel et le critère du 27/11, face à « mieux que Hermeto » ;
- le seuil N de la règle de choix du langage, ou une autre règle ;
- le consommateur de la portée (scan, revue humaine, porte, licences de la 13b) ;
- les deux lectures de « ne pas être bloqué ».

## Additif du 2026-12-03T23:39:27Z : J1 joué, effets sur ce cadrage

J1 a tourné sur « Lance J1 », en lecture seule ; verdicts et erratum dans [j1-verdicts.md](j1-verdicts.md). Effets, sans réécrire les sections au-dessus :
- **Section 3, ce que le verrou ne porte pas (P2)** : sur les verrous du corpus de Hermeto lui-même, 8 entrées du registre npm n'ont pas d'`integrity`, 71 entrées d'un autre registre n'ont qu'un sha1, et 4 dépendances `git+ssh` en ont une. Un outil strict refuse les 79 premières ou demande un complément relu : la contrainte B est confirmée.
- **Section 4, repli depuis le verrou (P5)** : le graphe tiré du verrou seul atteint toutes les entrées pour npm, pnpm, yarn 1, cargo et uv. Pour yarn berry, il faut en plus deux règles de yarn hors du verrou : les patchs intégrés (`~builtin<compat/…>`) et `resolutions` du `package.json`.
- **Section 4, rpm (P8)** : chaque paquet de `rpms.lock.yaml` porte `sourcerpm` ; le PURL `upstream=` s'écrit depuis le verrou. Aucun champ de licence.
- **Portée (P17 à P25)** : le verrou la porte pour npm (développement, optionnel), pnpm (directes de chaque `importer`) et Maven (`compile`, `runtime`, `test`, `provided`). Elle est absente du verrou pour yarn, cargo, bundler, Go et pip ; où elle se trouve n'est pas lu. La construction n'apparaît que par `requirements-build.txt` de pip. uv n'est pas tranché (aucun groupe dans le corpus).
- **Règle de choix du langage** : elle ne départage pas telle qu'écrite (erratum de J1). Ce que J1 montre :
  - l'existant Python (`fermer.py`) tient la moitié R et aucune arête ;
  - l'existant Go (Trivy, Syft, lus par motifs) tient des arêtes et une marque de développement pour plusieurs types, sans rien récupérer ni contrôler ;
  - personne ne distingue build et test, hors de la portée `test` de Maven ;
  - le coût d'import d'un lecteur Go est N.
- **Questions ajoutées** : une nouvelle règle de choix du langage, ou un essai de Syft comme lecteur de la moitié S ; la licence des journaux qui recopient du code de Hermeto, avant toute poussée. *Note du 2026-12-06 :* tranchée par le propriétaire (« Réduire » à la pointe, historique laissé ; voir la section Licence des journaux de [j1-verdicts.md](j1-verdicts.md)).

## Additif du 2026-12-03T23:51:53Z : outil à nous, sans lecteur ni générateur tiers

**Mots du propriétaire**, tels quels : « non on developpe dans un langage qui télécharge les dépendances comme le fait hermeto et génère les depndances comme le fait hermeto / on utilise pas syft ou autre ».

**Effets**, détaillés dans l'additif de même heure de l'ADR 0009 : options O1 et O2 écartées, restent O3 et O4 ; plus de générateur ni de lecteur tiers (Syft, Trivy, scalibr, `cyclonedx-gomod`, `pnpm sbom`…) ; la moitié S est écrite par l'outil depuis le verrou, les manifestes et les métadonnées. La section 4 (« Générateur mesuré ») ne sert plus que de point de comparaison ; ses colonnes « Repli » deviennent la voie principale. Question reportée : la règle de choix du langage, qui ne porte plus sur des lecteurs tiers.

## Additif du 2026-12-03T23:55:03Z : troisième pièce, l'environnement de construction

**Mots du propriétaire**, tels quels : « hermeto permet aussi de creer l'environnement pour que le binaire trouve ses dépendances il me semble ».

**Vérifié dans Hermeto 0.64.0** (copie contrôlée du corpus, lecture seule) : à côté de `fetch-deps`, deux commandes, `generate-env` (« Generate the environment variables needed to use the fetched dependencies », `interface/cli.py`, l. 437 à 463) et `inject-files` (« Inject the project files needed to use the fetched dependencies », l. 464 et suivantes). Relevé par motifs dans les backends :
- **variables d'environnement** : pip (`PIP_FIND_LINKS`, `PIP_NO_INDEX`, `CARGO_HOME` pour le Rust), uv (`UV_OFFLINE`, `UV_FIND_LINKS`, `UV_FROZEN`, `UV_NO_BINARY`), bundler (`BUNDLE_APP_CONFIG`, `GIT_CONFIG_COUNT`), pnpm (`PNPM_CONFIG_TRUST_LOCKFILE`), Maven (`MAVEN_ARGS`), yarn 1 (`YARN_YARN_OFFLINE_MIRROR…`), yarn berry (`YARN_ENABLE_MIRROR`, `YARN_GLOBAL_FOLDER`…), Go (non relevé par ce motif ; d'après la brique Konflux : `GOMODCACHE`, `GOPROXY=file://…`, `GOSUMDB=off`) ;
- **fichiers réécrits** (`ProjectFile`) : npm (verrou), pnpm, yarn, cargo (`config.py`), pip, uv, bundler, Maven. Le détail de chaque réécriture n'est pas lu.

**Sur la plateforme** (principale, `claude/focused-fermi-ul5y20`, lue par `git grep`) : aucune tâche en service n'appelle `generate-env` ni `inject-files`. Chaque consommateur écrit son propre environnement Go : `GOPROXY=file://…` sur la fermeture et `GOMODCACHE` neuf (`03-deps-closure/traefik.sh`, l. 59 et 60), `GOPROXY=off` avec `GOMODCACHE` (05 `preparer-rpm.signee.yaml`, l. 122 ; 06 `preparer-deb.signee.yaml`, l. 136). Le banc Nix de référence appelle `inject-files` mais écarte `generate-env` pour Go : cet environnement fait de la fermeture le `GOMODCACHE`, « que Go croit sans revérifier », et le banc B y a fait passer un zip altéré (`nix/reference/hermeto.sh`, l. 41 à 44 ; `konflux/resultats/README.md`, l. 160). La règle retenue : la fermeture servie en `GOPROXY` en lecture seule, caches neufs à chaque construction.

**`fermer.py`** n'a qu'une pièce de ce genre : `--deballer` (dépôts git nus et réglage git `insteadOf`, l. 5 et 433). Il n'écrit ni variables ni fichiers réécrits pour les autres types.

**Effet sur le cadrage** : l'outil a trois pièces, pas deux : **R** (récupérer et contrôler), **S** (SBOM), **E** (environnement de construction : variables et fichiers réécrits pour que la construction hors réseau trouve la fermeture). E est à écrire dans les deux langages. Pour Go, la règle mesurée de la plateforme (`GOPROXY` en lecture seule) est la référence, pas l'environnement de Hermeto.

## Additif du 2026-12-04T00:00:07Z : motif de Go, recommandation révisée

**Mots du propriétaire**, tels quels : « Go = un seul binaire et plus rapide / Pourquoi python et pas rust ou go ? / Et hermeto ne gère pas les licences, ni les arretes des sbom, ni leur type, etc » ; puis « en gros quel langage est le mieux à meme de remplir la tache pour le remplacement de hermeto ? ».

**Recommandation révisée : Go**, détaillée dans l'additif de même heure de l'ADR 0009 (bibliothèques standard de Go et de Rust relevées, prix en pièces comptées, `fermer.py` gardé comme oracle gelé, comparateurs repris tels quels). La recommandation Python donnée en séance n'est plus tenue. « Plus rapide » n'est pas mesuré. Restent ouverts : « ou autre » (bibliothèques tierces), « comme le fait Hermeto » (résultat ou méthode), qui construit l'image du binaire. Le titre « écrit en Go » de ce cadrage redevient exact.

## Additif du 2026-12-04T00:05:08Z : bibliothèques admises, état en vigueur

**Mots du propriétaire**, tels quels : « donc go te semble plus pertinent ? oui tierces admises ». Détail dans l'additif de 00:02:57Z de l'ADR 0009, corrigé ici sur deux points : aucune bibliothèque TOML ni YAML n'est choisie ni lue (N) ; `encoding/json` de Go 1.24.7 accepte les clés en double (testé), donc ce refus de `fermer.py` reste à écrire.

**L'état consolidé** est dans [etat-en-vigueur.md](etat-en-vigueur.md). Il remplace pour la suite les sections de ce cadrage que les additifs ont contredites, sans rien effacer. Il est proposé, **non validé**.
