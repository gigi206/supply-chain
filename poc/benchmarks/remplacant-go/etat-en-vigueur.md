# Remplaçant de Hermeto : état en vigueur, à valider

**Rédigé** à partir de 2026-12-04T00:05:08Z (`date -u`). **Statut** : **validé par le propriétaire le 2026-12-04, consigné à 00:07:24Z** (« je valide », réponse à « Retenez-vous O3 en Go et validez-vous cet état ? ») ; d'abord proposé, non validé. Aucune ligne de code de l'outil avant sa validation.

Ce texte **remplace**, pour la suite, les sections du [cadrage](README.md) que les additifs ont contredites (sections 1 à 9 et additifs du 03/12 au 04/12). Il n'efface rien : le cadrage, ses additifs, l'[ADR 0009](../../../docs/adr/0009-remplacant-hermeto-go.md) et les [verdicts de J1](j1-verdicts.md) restent tels quels, comme historique.

## 1. But (mots du propriétaire, dans l'ordre)

- « faire mieux que hermeto : ne pas être bloquer sur les langages qu'ils ne sait pas gérer ; générer les sbom avec les arretes, etc et préciser si c'est depenances de build, de tests, de run, etc et avoir les licences » ;
- « pouvoir générer en SPDX ou CycloneDX » ;
- « on developpe dans un langage qui télécharge les dépendances comme le fait hermeto et génère les depndances comme le fait hermeto ; on utilise pas syft ou autre » ; puis « tierces admises » (bibliothèques) ;
- « Go = un seul binaire et plus rapide ».

**Hermeto reste la référence et le repli en service** (décision du 27/11, non touchée) tant que l'outil n'a pas tenu ses témoins.

## 2. Décision proposée (ADR 0009, à trancher)

- **Option O3, en Go**. O1 (Hermeto + contrôles) et O2 (générateurs ou lecteurs tiers) sont écartées par les mots du propriétaire ; O4 (dégel du Python) n'est plus recommandée : elle ne remplit pas « un seul binaire ».
- **`fermer.py` reste gelé** (empreinte `2c396824`) et sert d'**oracle** pour la pièce R. La lettre du gel tient.
- **Le critère du 27/11** (« si c'est pour au final réécrire hermeto ») est levé par l'acceptation écrite de cet état, pas avant.
- **Ce qui reste propre à Go** face à Rust, une fois les bibliothèques admises : `golang.org/x/mod` de l'équipe Go (règles des zips de modules, `go.mod`, chemins), `go/build` et `go/parser` en standard (portée test ou exécution des modules Go sans lancer go), le précédent de l'attesteur (ADR 0008), la préférence du propriétaire. Rust n'est pas lu au-delà de sa bibliothèque standard et de quatre recherches sur crates.io. « Plus rapide » n'est pas mesuré.

## 3. Trois pièces

| Pièce | Ce qu'elle fait | Existant | Oracle de banc |
|---|---|---|---|
| **R** : récupérer et contrôler | lire le verrou, télécharger, contrôler chaque fichier contre le verrou, écrire la fermeture dans la forme que consomment la 05 et la 06 (Go en `cache/download`, npm à plat) | `fermer.py` (Python, 19 lecteurs, 177 refus tenus) : à porter | `fermer.py` lui-même, par `empreintes.py`, `comparer_fermetures.py`, `comparer_boms.py` (n'importent pas `fermer.py`, repris tels quels) |
| **S** : SBOM | composants, **arêtes**, **portée** quand elle est lisible, **licences déclarées**, empreintes contrôlées ; SPDX 2.3 et CycloneDX 1.6 | aucun : Hermeto n'écrit ni arête, ni licence, ni type d'arête | **aucun dans l'outil**. Les SBOM des générateurs déjà mesurés (Go : 368 composants, 2 697 arêtes ; yarn 4 : 661, 1 688) pourraient servir de témoins de banc, hors de l'outil, si l'exclusion « syft ou autre » ne couvre pas le banc (question 3) |
| **E** : environnement de construction | variables et fichiers réécrits pour que la construction hors réseau trouve la fermeture (ce que font `generate-env` et `inject-files` de Hermeto) | `--deballer` de `fermer.py` (git seul) ; pour Go, la règle de la plateforme : fermeture en `GOPROXY` en lecture seule, caches neufs | les consommateurs de la 05 et de la 06 |

**Aucun outil tiers n'est lancé** par S ni par E : ni générateur, ni gestionnaire de paquets. Exceptions possibles, à trancher type par type (question 2) : yarn 4 (checksum du zip fabriqué par yarn) et ce qui n'est lisible qu'en évaluant un fichier du projet (`Gemfile`).

## 4. Types, dans l'ordre

1. **Service d'abord** : `gomod` et `npm`, ceux qu'appellent les tâches de la 08 et de la 06.
2. **Puis Hermeto** : pnpm, yarn 1, yarn 4, cargo, pip, uv, bundler, Maven, generic.
3. **Puis au-delà** (« ne pas être bloqué », première lecture) : les 9 formats que `fermer.py` lit déjà hors de Hermeto (composer, conan, meson, cmake, sous-modules git, poetry, pipfile, gradle, nuget).
4. **Repli** (seconde lecture) : un format `generic` étendu, qui porte PURL, version, licence et portée.
5. **rpm** : selon la question 4.

## 5. Ce que S peut promettre, par type (J1, corpus de Hermeto)

| Type | Arêtes depuis le verrou | Portée | Licences déclarées |
|---|---|---|---|
| npm | oui (résolution des `node_modules`) | **au verrou** : développement, optionnel, pair | `license` dans 81 entrées sur 441 ; sinon `package.json` de chaque archive contrôlée |
| pnpm | oui (`importers`, `snapshots`) | **au verrou** pour les directes de chaque `importer` | `package.json` des archives |
| yarn 1 | oui | absente du verrou ; où elle se trouve : N | `package.json` des archives |
| yarn 4 | oui, avec deux règles de yarn hors du verrou (patchs intégrés, `resolutions`) | absente du verrou : N | `package.json` des archives |
| cargo | oui | absente du verrou : N | `Cargo.toml` des `.crate` |
| uv | oui | non tranché (aucun groupe dans le corpus) | métadonnées des roues et sdists |
| pip | **non** : le verrou n'a pas de graphe ; `Requires-Dist` des métadonnées, marqueurs à évaluer (N) | construction par `requirements-build.txt` seulement | métadonnées des paquets |
| bundler | N (J1 n'a relevé que les sections ; les `specs` ne sont pas lues) | absente du verrou ; les groupes sont dans le `Gemfile`, du code Ruby | `metadata.gz` des `.gem` |
| Maven | N (`lockfile.json`, structure non lue en détail) | **au verrou** : `compile`, `runtime`, `test`, `provided` | POM, parents hors verrou |
| gomod | `go.mod` des modules (N) | absente ; test ou exécution par `go/build` (N) | **aucune déclarée** : détectées seulement, ce qui relève de la 13b, en attente |
| generic | aucune | à porter dans le format étendu | à porter dans le format étendu |

**Pas de promesse « build, test, run » en bloc** : build et test ne sont distingués aujourd'hui que par Maven (`test`) et par le fichier à part de pip.

**Licences de Go** : sans `cyclonedx-gomod` (outil écarté) et sans la 13b (en attente), `gomod` n'aura aucune licence. C'est un manque face à « avoir les licences ».

## 6. Formats et bibliothèques (à choisir, rien n'est lu en détail)

| Usage | Candidat relevé | Version | Licence | Note |
|---|---|---|---|---|
| modules Go | `golang.org/x/mod` | v0.43.0 | BSD-3-Clause | 1 `require` |
| SPDX | `spdx/tools-golang` | v0.5.7 (12/01/2026) | code : Apache-2.0 **ou** GPL-2.0-or-later, au choix ; documentation : CC-BY-4.0 | SPDX 2.1 à 2.3 ; pas de SPDX 3 à l'étiquette |
| CycloneDX | `CycloneDX/cyclonedx-go` | v0.12.0 | Apache-2.0 | 4 `require` directs, 5 indirects ; défaut 1.7, écrire le 1.6 |
| PURL | `package-url/packageurl-go` | v0.1.7 | MIT | — |
| TOML, YAML | **à choisir (N)** | — | — | refus des ancres, alias et clés en double à vérifier ou à écrire |
| JSON | `encoding/json` (standard) | go 1.24.7 | — | **accepte les clés en double** (testé le 04/12 : la dernière valeur gagne) ; le refus de `fermer.py` (`commun.py`, l. 82 à 95) reste à écrire |

**SPDX 2.3** porte le type d'arête (`BUILD_`, `TEST_`, `RUNTIME_`, `DEV_DEPENDENCY_OF`…) ; **CycloneDX 1.6** ne porte la portée que par composant. Lecture de SPDX 2.3 par Grype 0.104.1 : N.

**Fermeture propre à l'outil** : avec des bibliothèques tierces, l'outil a ses propres dépendances. Il lui faut une fermeture contrôlée pour se construire hors réseau (`go.sum` et `vendor/` relus, ou fermeture produite par la plateforme), sans dépendre de lui-même au premier passage.

## 7. Questions ouvertes, et ce que chacune change

1. **Retenez-vous O3 en Go, et validez-vous cet état ?** Lève par écrit le critère du 27/11 ; ouvre la rédaction des prédictions du prototype, puis son code.
2. **« comme le fait Hermeto » : même résultat ou même méthode ?** Méthode : l'outil lance go, cargo ou yarn (classe 4, plus un seul binaire). Résultat : il ne lance rien, et yarn 4 demande de refaire le zip de yarn ou de croire le registre.
3. **L'exclusion « syft ou autre » couvre-t-elle aussi le banc ?** Sinon, les SBOM des générateurs servent d'oracle à la pièce S.
4. **rpm** : dans l'outil, ou laissé aux chaînes de la 05 et de la 06 (décision du 27/11) ? Le verrou porte `sourcerpm`.
5. **« ne pas être bloqué »** : plus de formats (ordre 3), repli `generic` étendu (ordre 4), ou les deux.
6. **yarn 4** : registre, yarn lancé, ou zip refait.
7. **Qui construit l'image du binaire** : la chaîne de la plateforme ou Nix ; et d'où vient la chaîne Go (nixpkgs, avec la parade `hashedMirrors = []` des constats M2 et DC1, ou autre).
8. **Ce que le verrou ne porte pas** (entrées sans empreinte : 8 npm sans `integrity` et 71 en sha1 seul dans le corpus) : refus, ou complément relu, type par type.
9. **Journaux qui recopient du code GPL de Hermeto** (`j1-hermeto-extraits-1`, section Hermeto de `j1-releve-*`) : les garder, les réduire ou les sortir avant toute poussée.

**Additif du 2026-12-04T00:07:24Z** : la question 1 est tranchée (« je valide ») : O3 en Go est retenue, cet état est en vigueur, et le critère du 27/11 est levé par écrit pour ce remplaçant. Les questions 2 à 9 restent ouvertes.

## 8. Ensuite (état validé le 04/12)

- prédictions du prototype, écrites avant sa première mesure ;
- prototype sur les types du service (`gomod`, npm), comparé à `fermer.py` par les comparateurs existants, avec les témoins négatifs de la section 6 du cadrage ;
- aucun déploiement ni signature sans accord par jalon.

**Additif du 2026-12-04T01:19:01Z** : sur la demande du propriétaire (« vérifie avant que tu peux tenir tous les langages en go […] tu codes tout sans t'arrêter en go »), le [verdict de faisabilité](faisabilite-go.md) et les [prédictions](predictions-prototype.md) ont été commités avant le code (`57102cea`). Le prototype [fermeture/](fermeture/README.md) couvre tous les types de `fermer.py`, plus rpm, au-delà des seuls `gomod` et npm de cette section. Mesures et verdicts : [verdicts-prototype.md](verdicts-prototype.md). Les choix faits sur les questions 2 à 9 sont ceux de l'oracle et restent **à confirmer**. L'ADR 0009 reste « Proposé ». Rien n'est poussé.

**Additif du 2026-12-04T10:10:11Z** : seconde passe, sur la demande du propriétaire de vérifier les arêtes et la pièce E type par type, de passer le code source en anglais (« pas de verbe en français comme deballer ») et de faire fonctionner deb et rpm. L'outil s'appelle désormais `closure` (sous-commandes `fetch`, `propose`, `env`, `inject`, `unpack`, `read`). Le type `deb` est ajouté (format `debs.lock.yaml` défini par l'outil) ; la question 4 (rpm dans l'outil) est tranchée de fait par la demande. Prédictions : [predictions-suite.md](predictions-suite.md) ; mesures et verdicts : [verdicts-suite.md](verdicts-suite.md). Les choix nouveaux (nom, format deb, dépendances riches conditionnelles, liste SPDX) et les questions 2, 3 et 5 à 9 restent **à confirmer**. L'ADR 0009 reste « Proposé ». Rien n'est poussé.

**Additif du 2026-12-06T21:09:10Z** (heure du relevé qui suit la réponse) : la question 9 est tranchée par le propriétaire.
Journaux à la pointe : « Réduire ». `j1-releve.py` n'écrit plus que le fichier et la ligne de Hermeto, sans le code ; il est
rejoué en un nouveau relevé numéroté, et les journaux qui recopient du code de Hermeto sortent du suivi git (copie gardée hors
git), sans retouche à la main. Historique : « Laisser l'historique », aucune réécriture ; le commit `a7e669a2` garde ces
journaux dans l'historique de la branche. Les journaux `hermeto-releve-*` des fermetures, déjà poussés sur `claude/argo-l3`,
ne sont pas touchés (hors de ce dossier). Détail et mesures : [j1-verdicts.md](j1-verdicts.md), section Licence des journaux.

**Additif du 2026-12-06T21:43:33Z** (heure relevée juste après les réponses) : réponses du propriétaire aux questions 2, 3 et
5 à 8. Chaque question rappelait l'état en vigueur et proposait de le confirmer.
- **Q5 et Q8** : « Confirmer les deux ». Q5 est tranchée : les deux. Tous les formats de l'oracle sont lus, plus rpm et deb,
  avec le repli generic `closure-1.0` (purl, version, cpe, license, scope `dev` ou `build`, chacun en option). Q8 est tranchée :
  une entrée sans empreinte forte est refusée, sauf si un complément relu (`closure-supplement.json`) en donne une. Ce
  complément, proposé par `closure propose`, repose sur la confiance au premier usage, et le dit.
- **Q7** (tranchée depuis, voir « Image de prefetch ») : « Laisser ouverte ». La question reste ouverte jusqu'à la revue de l'ADR 0009 pour « Accepté ».
- **Q3** : tranchée, en ces mots : « tu peux utiliser ce que tu veux. Le but ici est de les écrire toi même. Tu peux utiliser
  syft, cdxgen ou autre ou toi meme pour vérifier le résultat produit. Le but est de générer un sbom parfait et aucun outil ne
  sait le faire propremet actuellement ». L'outil écrit donc lui-même ses SBOM, et tout outil peut servir à vérifier le
  résultat. Que les autres outils ne savent pas écrire ces SBOM proprement est l'avis du propriétaire, pas une mesure. Aucune
  comparaison n'est encore lancée, et Grype attend toujours l'accord pour le téléchargement de sa base.
- **Q2 et Q6** : l'état proposé (« même résultat, closure ne lance que git, sauf yarn 2+ dans la façade ») n'est **pas
  confirmé**. Réponse : « on s'est mal compris, je veux utiliser les vrais binaires d'origine pour être fiable, je ne veux en
  aucun cas me substitué au binaire d'origine. Et il ne faut pas faire exécuter de script de fetch comme le fait hermeto appelé
  par les binaires d'origine car il y aurait un risque ». **La portée reste à préciser**, par une question posée juste après :
  quelle phase est visée, et ce que couvre « script ». Tant qu'elle n'est pas précisée, aucune règle ni aucun code ne change,
  et les chapitres déjà validés restent tels quels.
- **Encore ouverts** (tranchés depuis : « Confirmer et grouper (Reco.) », 2026-12-23, section 11 de verdicts-suite.md) : les choix de la section 10 de [verdicts-suite.md](verdicts-suite.md) (nom `closure`, format
  `debs.lock.yaml`, `if` et `unless` de rpm en arêtes optionnelles, liste SPDX tirée de l'image cdxgen, Grype et schéma SPDX
  2.3), et « `provided` vaut `build` ».

**Additif du 2026-12-06T22:23:02Z** (heure relevée juste après les réponses) : portée de la réponse aux questions 2 et 6.
- **Phase** : « Aussi au téléchargement ». La question rappelait que la construction hors réseau utilise déjà les vrais
  binaires, et que Hermeto ne lance l'outil d'origine au téléchargement que pour gomod, yarn 1, yarn 4 et cargo. Désormais,
  pour chaque type, le vrai binaire télécharge, puis closure contrôle chaque fichier contre le verrou et écrit le SBOM. On va
  donc plus loin que Hermeto pour npm, pnpm, pip, uv, bundler et Maven. closure reste un seul binaire, mais chaque
  gestionnaire doit être présent au prefetch, ce qui pèse sur Q7.
- **Scripts** : « hermeto applique dejà ce principe, tu peux regarder son travail ». La règle est à lire dans Hermeto 0.64.0 :
  comment il empêche, type par type, le binaire qu'il lance d'exécuter du code. Elle sera citée en fichier et ligne, sans
  copier de code GPL.
- **Suite** : un cadrage, commité avant tout code, avec un tableau par type. Chaque ligne donne la commande de
  téléchargement, la façon dont les scripts sont bloqués (Hermeto, puis la mesure), ce que closure contrôle encore contre le
  verrou, et N là où rien n'est mesuré. Le refus d'un type, ou son maintien au téléchargement par closure, se décidera d'après
  ce tableau. Les chapitres validés restent en place jusque-là.

Cadrage général qui suit cette réponse, à sec : [cadrage-binaires-origine.md](cadrage-binaires-origine.md). Il corrige « pour chaque type » : generic n'a pas de binaire d'origine, et rpm et deb restent à trancher.

**Additif du 2026-12-07T09:59:56Z** (heure relevée juste après la réponse) : chapitre gomod par le vrai go, **clos**.
- **Réponse** : « Je valide », à « Valides-tu les choix de session du chapitre gomod ? ».
- **Pour gomod, en vigueur** :
  - closure ne télécharge plus de module Go. Il garde ses portes, puis lance `go mod download -json` seul, le `go` du `PATH`,
    sur une copie jetable des sources. L'environnement est celui de la section 2 du cadrage, avec `GOSUMDB=off` et
    `SSL_CERT_FILE` transmis, et la télémétrie est coupée ;
  - chaque `.zip` et chaque `.mod` est contrôlé contre le `go.sum` lu avant go, et chaque `.info` par sa `Version` (voie
    médiane). Le contrôle se fait tout ou rien par paquet, souple pour un paquet vendorisé ;
  - go décide de l'ensemble des modules ;
  - `--cache` n'est pas lu pour gomod ;
  - go est relancé jusqu'à 5 fois, comme dans Hermeto.
- **Validé avec ses conséquences** :
  - un `go.sum` ou un `go.work.sum` incomplet fait refuser tout le paquet ;
  - la copie et le modcache sont écrits sous la sortie ;
  - gomod a besoin du réseau ou d'un mandataire ;
  - un refus certain attend 15 s ;
  - go suit les redirections du `GOPROXY`, même hors du préfixe d'un mandataire.
- **Détail** : [cadrage-gomod-binaire.md](cadrage-gomod-binaire.md) et [verdicts-gomod-binaire.md](verdicts-gomod-binaire.md),
  rejeu 26 sur `aae3c741`.
- **Restes nommés** :
  - GM11 (façade sur le corpus gomod) ;
  - `SSL_CERT_DIR`, `HTTPS_PROXY` et `NO_PROXY` ;
  - `Origin` des `.info` pour le SBOM ;
  - Q7 ;
  - la chaîne non vérifiée d'`aretes_gestionnaires.py`.
- **Suite** : le chapitre suivant de [cadrage-binaires-origine.md](cadrage-binaires-origine.md) (D3 par chapitre), et la
  réouverture de yarn 2+ (vrai registre).
- **Correction après la clôture (2026-12-07, `c9a832b2`, rejeu 27)** : l'appel à `go version`, qui sert au journal, héritait du
  dossier courant et de l'environnement de l'appelant (chaîne cherchée par `GOTOOLCHAIN` ou un `go.mod` plus haut, télémétrie sous
  le `HOME` de l'appelant). Il tourne désormais sous le même environnement que le téléchargement, dans un dossier jetable.
  « Télémétrie coupée » vaut donc pour les deux appels. Voir [verdicts-gomod-binaire.md](verdicts-gomod-binaire.md). Correction
  **validée** (« Je valide », relevé 2026-12-07T11:03:45Z).

## yarn 2+ par le vrai registre (2026-12-07, validé : « Je valide », 2026-12-07T14:14:25Z)

- **Décisions** : D2 « Vrai registre » (06/12), DY1 « Comme gomod », DY2 « Complément », choix de session validés, portes du
  cœur « Refuser » (07/12). Détail : [cadrage-yarn-registre.md](cadrage-yarn-registre.md) et
  [verdicts-yarn-registre.md](verdicts-yarn-registre.md), rejeux 28 et 29 (`860dccba`).
- **En vigueur** :
  - le vrai yarn télécharge yarn 2+, dans `closure fetch` comme dans la façade, depuis le mandataire du type ou
    `https://registry.yarnpkg.com` ;
  - fermeture en `deps/yarn/cache`, chaque zip contrôlé contre `yarn.lock`, ou contre le complément et le contenu de l'archive
    pour un zip conditionnel ;
  - portes appliquées par le cœur ;
  - `closure env` sert yarn 2+.
- **Défaut corrigé du chapitre du 04/12** : yarn lisait les réglages d'un dossier parent de la sortie (et, quand la sortie est
  dans les sources, ceux que le projet y pose). yarn lit désormais un fichier de réglages dont le nom est tiré au hasard à
  chaque lancement, et ni `.corepack.env` ni `.env.yarn` (rejeu 29 sur `860dccba`).
- **Prix** : `yarn-traefik` est comparé à Hermeto et non plus à l'oracle. Les 42 paquets des autres architectures sont au SBOM
  sans empreinte ni licence. Un projet yarn 2+ à `link:`, `portal:`, `file:`, git ou https est refusé par le cœur.

## npm par le vrai npm (2026-12-07, validé : « Je valide », 2026-12-07T21:40:11Z)

- **Décisions** (07/12) :
  - DN1 « npm ci par plateforme », DN2 « Remettre la forme » ;
  - git « Archives locales », https « npm les télécharge » ;
  - DN3 révisé « Sans, puis avec » ;
  - https sans `integrity` « Je confirme » ;
  - identifiants du mandataire « Oui, il en faut » et « Les deux » ;
  - choix de session de la conception « Je valide ».

  Détail : [cadrage-npm-binaire.md](cadrage-npm-binaire.md) et [verdicts-npm-binaire.md](verdicts-npm-binaire.md) ; la suite des identifiants est dans [verdicts-mandataires.md](verdicts-mandataires.md) ; rejeux
  30 et 31 (`c3e531bd`).
- **En vigueur** :
  - pour un package-lock, le vrai npm 10 (node 22, `node <npm>/bin/npm-cli.js`) télécharge les archives du registre et
    https, dans `closure fetch` comme dans la façade :
    - sur une copie sans scripts ni `.npmrc`, sous `<sortie>/.tmp-npm` (0700), avec un environnement vidé ;
    - avec le registre fixé (le mandataire du type npm, ou `https://registry.npmjs.org/`) ;
    - un `npm ci --ignore-scripts` par triplet de plateforme ;
    - sans `--legacy-peer-deps` d'abord, puis avec sur `ERESOLVE` ou `EUSAGE` ;
  - closure relit le cache de npm, contrôle chaque archive contre le verrou et l'écrit à plat comme avant (`deps/npm`,
    `deps/npm-url`), tout ou rien par paquet ;
  - les entrées git sont clonées par closure (`deps/git`), puis empaquetées en archives locales pour npm ;
  - une https sans `integrity` est refusée avant npm, sauf complément revu ;
  - une URL des sources qui n'est pas en https, qui porte un identifiant, qui vise un autre port que 443 ou l'origine du
    mandataire est refusée avant npm ;
  - les identifiants du mandataire npm (variables `HERMETO_NPM__PROXY_LOGIN` et `__PROXY_PASSWORD`, ou fichier) vont à npm
    dans son propre fichier de réglages (0600), jamais journalisés. Ceux d'un autre type demandé étaient refusés jusqu'au
    chapitre « mandataires » (section suivante), ceux d'un type non demandé sont ignorés ;
  - `--cache` n'est pas lu pour npm.
- **Prix et écarts nommés** :
  - npm contourne la liste d'hôtes et suit les redirections ;
  - les https hors registre sont jointes en direct, même sous mandataire ;
  - les identifiants sont renvoyés sur une redirection vers le même nom d'hôte ;
  - un optionnel sauté pour `engines` fait refuser ;
  - les archives git locales n'ont ni `.git` ni sous-modules ;
  - la relance se fait sur `EUSAGE`, code générique ;
  - `.tmp-npm` n'est pas effacé si closure est tué ;
  - l'image de service doit porter node 22 et npm 10.
- **Restes nommés** :
  - identifiants mesurés sur le banc, pas sur le vrai Nexus authentifié ;
  - chapitre « mandataires » : identifiants des autres types, mandataire et identifiants dans `closure fetch` ;
  - autres versions de npm et de node ;
  - `peerDependencies` d'un espace de travail.
- **Suite** : le chapitre « mandataires », ou le chapitre suivant de [cadrage-binaires-origine.md](cadrage-binaires-origine.md),
  au choix du propriétaire.

## Mandataires et identifiants (2026-12-08, validé : « Je valide », 2026-12-08T11:27:50Z)

- **Décisions** : Q1 « (a') Sur option » (07/12, 21:54:39Z), Q2 « Sans marque (Reco.) » (08/12, 08:52:20Z). Détail :
  [cadrage-mandataires-identifiants.md](cadrage-mandataires-identifiants.md) et [verdicts-mandataires.md](verdicts-mandataires.md),
  rejeux 32 (`924d1115`) et 33 (`5c155336`).
- **En vigueur** :
  - les identifiants de tout type demandé sont honorés, avec les règles de Hermeto, par le paquet commun `internal/regproxy`
    (façade et `closure fetch`) : gomod par un `netrc` (0600, `GOAUTH=netrc`), yarn 2+ par `npmAuthIdent` en base64 (0600),
    npm comme avant, pip, pnpm, bundler et cargo par l'en-tête Basic du client de closure sous le préfixe du mandataire ;
    (état du 08/12 ; depuis, pip, pnpm, cargo et bundler passent par leur vrai binaire et ses fichiers : voir leurs sections) ;
  - jamais journalisés, ni écrits dans les sorties, ni passés en argument (canaris et leur base64 cherchés : 0) ;
  - go n'est pas relancé, et le client de closure n'envoie plus d'identifiants, après un 401 ou un 403 ;
  - `closure fetch --hermeto-proxies` et `--hermeto-config <fichier>` lisent les mandataires et leurs identifiants ; sans ces
    options, rien n'est lu ; avec, la sortie est égale à celle de la façade (hors le `bom.json` façon Hermeto) ;
  - une URL de mandataire qui porte `@` est refusée sans être montrée.
- **Prix et écarts nommés** : voir [verdicts-mandataires.md](verdicts-mandataires.md) (portée de go sur l'hôte et le port ;
  avec un mot de passe faux, 810 demandes de yarn et 482 de npm ; arrêt du client pour tous les mandataires après un 401
  ou un 403 ; écarts avec Hermeto).
- **Restes nommés** : chapitres « vrai binaire » de pip, pnpm, bundler et cargo ; vrai Nexus authentifié.
- **Suite** : le chapitre suivant de [cadrage-binaires-origine.md](cadrage-binaires-origine.md) (pnpm, cargo, pip, bundler…),
  au choix du propriétaire.

## cargo par le vrai cargo (2026-12-08, validé : « Je valide », 2026-12-10T15:49:34Z)

- **Décisions** : « cargo (Reco.) » (11:32:15Z) ; D-C1 « cargo vendor (Reco.) » et D-C4 « Mesurer le vrai Nexus (Reco.) »
  (12:41:38Z) ; D-C2 « Clones de closure (Reco.) » et D-C3 « Remettre la forme (Reco.) » (12:45:27Z) ; « Vrai cargo + porte »
  (13:16:38Z). Détail : [cadrage-cargo-binaire.md](cadrage-cargo-binaire.md) et
  [verdicts-cargo-binaire.md](verdicts-cargo-binaire.md), rejeu 34 (`b435f388`).
- **En vigueur** :
  - le vrai cargo 1.99.1 télécharge les crates de registre d'un paquet `cargo` (`cargo vendor --locked --versioned-dirs
    --respect-source-config`, dossier jeté), dans `closure fetch` comme dans la façade ; closure relit les `.crate` d'origine du
    cache de cargo, contrôle chacun contre `Cargo.lock` et les écrit à plat comme avant (`deps/cargo`), tout ou rien par paquet ;
  - cale rustup ou mise refusée (nom du chemin résolu, puis sonde sans réseau) ; copie sans `.cargo/` ni `.git` ; `PATH` réduit
    à cargo (et git) ; `HOME` et `CARGO_HOME` neufs ; rustc non lancé ;
  - parent à `.cargo/config*`, ou à `[workspace]` quand le paquet n'a pas le sien : refus qui nomme le fichier ;
  - dépendances git clonées par closure, lues par cargo en `file://` ;
  - sous mandataire, une porte lit `config.json` comme cargo avant de le lancer, sans identifiants puis avec s'il les demande :
    identifiants refusés (401, 403) ou absents, ou `config.json` qui exige une connexion sans déclarer `auth-required` :
    refus, cargo non lancé ; lecture anonyme sans `auth-required` : cargo lancé sans identifiants (journalisé) ; règle du
    `dl` (X5) gardée ;
  - `--cache` non lu pour cargo ; crates des sdists de pip inchangées (client de closure).
- **Prix et écarts nommés** : voir [verdicts-cargo-binaire.md](verdicts-cargo-binaire.md) (`requireAuthentication` requis
  pour un mandataire à identifiants, comme pour Hermeto, et un dépôt sert cargo avec identifiants ou sans ; compte limité un
  temps par le Nexus après un mot de passe faux sans porte ; refus de `~/.cargo/config.toml` ; `.cargo/` du projet ignoré ;
  `index.crates.io` joint en direct sans mandataire ; écarts avec Hermeto).
- **Restes nommés** : sous-modules git (N) ; `requireAuthentication` du Nexus du propriétaire (N, « Je ne sais pas ») ; chapitres « vrai
  binaire » de pip, pnpm et bundler.

## pnpm par le vrai pnpm (2026-12-10, validé : « Je valide », 2026-12-10T21:08:12Z)

- **Décisions** : « pnpm » (chapitre ouvert à 15:50:33Z) ; D-P3 « Forme de pnpm (Reco.) » (16:59:19Z), reconfirmée « Garder
  forme pnpm » (18:26:56Z) ; D-P2 « pnpm de l'hôte », D-P4 « Liste + retrait », D-P5 « Refuser », D-P6 « sha256 d'index.db »
  (18:27:52Z) ; SHA-256 d'archive « Accepter, nommé » (19:16:47Z) ; autorité TLS « Accepter, nommé » (21:01:30Z). Détail : [cadrage-pnpm-binaire.md](cadrage-pnpm-binaire.md)
  et [verdicts-pnpm-binaire.md](verdicts-pnpm-binaire.md), rejeu 35 (`946caa34`).
- **En vigueur** :
  - le vrai pnpm 12.26.0 de l'hôte télécharge les paquets d'un `pnpm-lock.yaml` dans son magasin, `deps/pnpm/store/v11`
    (`pnpm install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore`, toutes les plateformes du verrou,
    `trustLockfile`, registre fixé), dans `closure fetch` comme dans la façade ; plus de `.tgz` pour pnpm ;
  - closure contrôle le magasin, tout ou rien pour tous les paquets pnpm d'une demande : sha512 de chaque fichier égal à son
    nom ; clés de `index.db` (lues par un lecteur SQLite écrit dans closure, voisins `-wal`, `-journal`, `-shm` refusés)
    exactement égales aux `integrity` du verrou ; `closure.json` liste chaque fichier et `index.db` ;
  - cale de mise refusée ; copie sans `.npmrc`, `.pnpmfile.cjs`, `.git`, `node_modules` ; `pnpm-workspace.yaml` réduit à la
    liste D-P4 (`patchedDependencies`, `configDependencies` refusés) ; `PATH` réduit au lien vers pnpm ; version épinglée par le
    projet ignorée et journalisée ;
  - entrées git et `tarball` distantes refusées (D-P5) ; entrées locales admises dans le paquet, refusées hors ;
  - `closure env` sert le magasin (hors ligne, gelé, `trustLockfile`, bascule coupée), recontrôle chaque fichier et refuse un
    fichier non listé ; sous mandataire, identifiants dans un fichier à part (0600), marque du SBOM posée explicitement ;
    `--cache` non lu pour pnpm.
- **Prix et écarts nommés** : voir [verdicts-pnpm-binaire.md](verdicts-pnpm-binaire.md) (archive contrôlée par pnpm seul ;
  SHA-256 d'archive absent du SBOM ; `index.db` non reproductible ; fichier altéré à date remise installé par le chemin
  Konflux ; liens durs magasin ↔ `node_modules` ; redirections suivies ; `pnpm_e2e_v10` refusé par D-P5 ; `SSL_CERT_FILE`
  pris par pnpm comme seules racines, écart avec Hermeto, « Accepter, nommé », relevé 2026-12-10T21:01:30Z).
- **Restes nommés** : espaces de travail à plusieurs projets (N) ; jsr ; versions de pnpm autres que 12.26.0 ; Z3 pnpm
  (`nexus_capture.sh`) non rejoué ; chapitres « vrai binaire » de pip et bundler.

## pip par le vrai pip (2026-12-10, validé : « Je valide », 2026-12-11T09:31:31Z)

- **Décisions** : « pip (Reco.) » (chapitre ouvert, 2026-12-10T21:28:25Z) ; « (a) Partage (Reco.) » et « Effacer (Reco.) »
  (21:48:48Z) ; « b : URL directe (Reco.) » (22:23:12Z). Détail : [cadrage-pip-binaire.md](cadrage-pip-binaire.md) et
  [verdicts-pip-binaire.md](verdicts-pip-binaire.md), code `74dc4614`, rejeu 36 (`3ec6a197`), recapture du vrai Nexus
  (`d4c8c1f3`) et passage 36b des témoins sur cette capture (`e67d6ce7`).
- **En vigueur** :
  - partage : le vrai pip 26 télécharge les **roues** ; closure garde le téléchargement des **sdists** (`pip download` d'un
    sdist exécute son backend, PI-1 et PI-2), de leurs crates et des dépôts git, dans `closure fetch` ; la façade passe par le
    même code (`closure.Fetch`), sans mesure avec des roues ; sans `allow_binary` ni `binary`, pip n'est pas lancé ;
  - closure lit l'index comme avant (portes de préfixe comprises), puis donne à pip, pour chaque roue, une ligne
    `<nom> @ <URL> --hash=<alg>:<hex>` (verrou 0600 ; empreintes sha256, sha384 et sha512 du verrou, refus s'il n'y en a
    aucune), avec `--no-index`, `--no-deps`, `--require-hashes`,
    `--only-binary=:all:`, `--isolated`, `--keyring-provider disabled`, `--retries 1`, `--timeout 60`, les étiquettes tirées du
    nom de la roue et `--ignore-requires-python` ; une invocation par roue, 8 au plus en même temps, 1800 s au plus chacune ;
  - porte avant pip, refus de la roue : dernier segment de l'URL qui ne finit pas par `.whl` (l'URL est jugée, pas le
    `filename` de l'index), URL hors de la liste revue ou du préfixe du mandataire, URL non `https`, requête, fragment,
    identifiants, blanc ou caractère de contrôle dans l'URL, hôte donné par une adresse IP, nom de roue illisible, nom de
    projet inattendu ;
  - interpréteur : `CLOSURE_PYTHON` (chemin absolu) ou `python3` du `PATH` ; cale de mise refusée (cible résolue qui ne se
    nomme pas `python3` ou `python3.<n>`) ; pip 26 seul admis, sinon refus de toutes les roues avec la raison ; lien `python3`
    dans un dossier neuf ;
  - environnement de pip entier : `PATH` réduit à ce lien, `HOME` et `TMPDIR` neufs, `PIP_CONFIG_FILE=/dev/null`,
    `SSL_CERT_FILE` de l'appelant s'il est posé, `NETRC` sous mandataire à identifiants ; ni `PIP_*`, ni `HTTPS_PROXY` ; stdin
    sur `/dev/null`, dossier courant neuf ;
  - identifiants : fichier netrc 0600 (une ligne, `\` et `"` échappés ; retour à la ligne ou caractère de contrôle refusé sans
    montrer la valeur) ; jamais dans le verrou ni au journal ; **garde** : sous identifiants, la première roue passe seule,
    et tout échec de pip arrête les lancements suivants sous identifiants (« not run with the proxy credentials, after the
    failure of <roue> ») ;
  - après pip : un seul fichier régulier, du nom attendu, de taille bornée ; closure recalcule ses empreintes, les compare au
    verrou et l'écrit lui-même sous
    `deps/pip/<nom>` ; `closure.json`, `closure env`, SBOM et marque de mandataire inchangés ; `--cache` non lu pour les
    roues.
- **Prix et écarts nommés** : voir [verdicts-pip-binaire.md](verdicts-pip-binaire.md) et la conception
  ([cadrage-pip-binaire.md](cadrage-pip-binaire.md), « Écarts nommés à la conception ») :
  - plus loin que Hermeto, qui ne lance pas pip ; le binaire au téléchargement ne vaut que pour les roues, un sdist restant
    au client de closure ;
  - redirections suivies par pip, même hors du préfixe (PI-23, PI-24) ; vers un autre port du même hôte, les identifiants du
    netrc suivent ; vers un autre hôte, pip suit sans les porter (PW13) ;
  - mandataire pip donné par une adresse IP : roues refusées (truststore), sdists admis ;
  - `SSL_CERT_FILE` s'ajoute aux racines du système, comme Hermeto (à l'inverse de pnpm) ; `HTTPS_PROXY` non passé à pip ;
  - pip 25 refusé ; un `CLOSURE_PYTHON` dans un venv mène, une fois résolu, à l'interpréteur de base (non mesuré) ;
  - coût : une invocation par roue, de 0,6 à 0,8 s de démarrage chacune. La demande entière de `pip-sigstore` (330 roues et
    26 sdists) prend 66 s face à PyPI (essai) et 47 s sous le mandataire de banc (PW3), 8 roues à la fois. En phase 3, les
    seules roues, lancées une à une, ont pris 223 s sous mandataire (médiane 0,67 s). Le démarrage de pip est passé de 0,30 à
    0,68 s entre deux phases, sans cause établie (PI-27) ;
  - `lsb_release` et `uname` tentés par pip à chaque roue, introuvables dans le `PATH` réduit ;
  - PW6 : avec un mot de passe à retour à la ligne, pip n'est pas lancé, mais le client de closure a déjà envoyé l'en-tête
    une fois à l'index (règle du chapitre mandataires, inchangée) ;
  - comptes de la garde selon l'ordre d'arrivée (PW10 : 2 ou 1 roue refusée après l'échec).
- **Mesuré face au vrai Nexus** (Nexus 3.94.0 de banc) : roues servies en `200 application/zip` sans redirection, avec ou sans
  identifiants ; pip porte les identifiants par le netrc ; captures rejouées, et les témoins PW servent désormais la capture
  authentifiée (passage 36b, une seule ligne au `diff`).
- **Restes nommés** : Q7, l'image de prefetch doit porter Python et pip 26 ; façade avec des roues (même code, aucun banc ne
  la lance avec `allow_binary` ou `binary` pour pip) ; versions de pip autres que 26 ; redirection vers un autre hôte sous le
  vrai Nexus (non mesurée) ; chapitre « vrai binaire » de bundler (ouvert le 2026-12-11, section « bundler par le vrai gem ») ;
  ajouté le 2026-12-14 (lu, non mesuré) : sous `--wheels`, les roues d'un `uv.lock` ou d'un `poetry.lock` partent aussi à pip,
  car l'aiguillage se fait sur le type `pypi` et l'adresse, et non sur le verrou (`before.go`:396-421, `sources.go`:109-117).
  Seul `pip-git` passe `--roues` au banc (`banc/diff_fermetures.py`:84). Choisir entre binaire d'origine et substitution
  revient au propriétaire ([cadrage-maven-binaire.md](cadrage-maven-binaire.md), additif).
- **Choix de session, validés avec le chapitre** : pip 26 seul ; `CLOSURE_PYTHON`, sinon le `PATH` ;
  `--ignore-requires-python` plutôt qu'une version calculée ; `--retries 1`, 8 roues à la fois, 1800 s par roue ; garde des
  identifiants ; refus des roues sous un mandataire donné par une adresse IP ; redirections de pip suivies ; `SSL_CERT_FILE`
  ajouté aux racines et `HTTPS_PROXY` non passé ; venv résolu vers l'interpréteur de base.
- **Additif du 2026-12-11, après la validation : façade avec des roues mesurée** (choix « Façade (Reco.) » ; banc seul,
  outil inchangé ; [verdicts-pip-binaire.md](verdicts-pip-binaire.md), « Façade avec des roues »). Ce reste nommé est levé
  pour `allow_binary: true`. La mesure fait apparaître trois écarts avec Hermeto, antérieurs au chapitre (`5fafd8b1`) et
  absents de la validation :
  - `allow_binary: true` : même fermeture que `closure fetch --wheels` (356 fichiers, mêmes demandes au mandataire, 331
    lancements de `python3`, aucun canari) ;
  - **filtre `binary` ignoré pour pip** : `binary: {}` et `binary: {"packages": …}` donnent toutes les roues du verrou (330).
    Le filtre de Hermeto en retient 74 pour `{}`. Avec `packages`, Hermeto ne garde que les roues des paquets nommés, sans
    leur sdist. rpm refuse un filtre autre que `:all:`, et bundler toute demande binaire ;
  - **formes d'entrée** (mesuré par le modèle d'entrée de Hermeto) : une clé inconnue dans `binary` est acceptée, alors que
    Hermeto la refuse ; `allow_binary: "true"` ne donne aucune roue, alors que Hermeto les prend toutes ;
  - **SBOM** : `bom.json` ne porte pas `hermeto:pip:package:binary`. mobster `4e1b13c` ne la lit pas : c'est une conséquence
    de la décision d'identité de la 06 (seule `hermeto:found_by` imite Hermeto), nommée sans décision nouvelle ;
  - comptes de la garde : PW10 a refusé 3 roues après l'échec (la variation nommée était « 2 ou 1 »), puis 4 au rejeu 38
    (ordre d'arrivée, `pip.go` inchangé) ; en PW4b, la roue nommée change selon la tâche qui prend la garde la première ;
  - filtres et formes d'entrée : à décider par le propriétaire ; toute correction change l'outil et demande un rejeu complet.
- **Additif du 2026-12-11 : la façade refuse ce qu'elle n'applique pas** (décision « Refuser (Reco.) », relevé
  2026-12-11T09:59:55Z ; outil `7c01e4ee` ; rejeu 37 sur `55c64d32`, code 0 ; [verdicts-pip-binaire.md](verdicts-pip-binaire.md),
  « Rejeu 37 ») :
  - `allow_binary` lu comme le modèle d'entrée de Hermeto (booléen pydantic souple : `"true"`, `"yes"`, `1`… vrais ;
    `"false"`, `"no"`, `0`… faux ; autre chose, code 4) ;
  - `binary` admis seulement avec `arch`, `os` et `py_impl` à `:all:` (et `abi`, `packages` absents ou à `:all:`,
    `py_version` et `platform` nuls), équivalent alors à `allow_binary: true` ; tout autre filtre, code 8 ; une forme
    invalide (clé inconnue, chaîne vide, type faux), code 4, contrôlée avant le filtre ; `binary` prime sur `allow_binary`,
    comme chez Hermeto ;
  - demande où certains paquets pip veulent des roues et d'autres non : code 8 (closure prend les roues pour toute la
    demande) ;
  - bundler lit `allow_binary` de la même façon et refuse toute demande binaire (code 8), comme avant. Deux changements
    neufs : `allow_binary: "true"` (chaîne), lu faux avant (`wheels()`, `55c64d32~3`) et donc accepté sans gemme binaire,
    est désormais refusé (code 8) ; une forme invalide d'`allow_binary` donne le code 4 (tests `TestParseInputWheels`,
    `hermeto_test.go`:694-698, verts au rejeu 37 ; pas de passage de la façade) ;
  - les refus arrivent avant tout téléchargement (journal du mandataire vide) ;
  - écarts 1 et 2 levés par refus, pas par le filtre de Hermeto. Prix : `binary: {}`, accepté par Hermeto (74 roues), est
    refusé ; écrire les trois `:all:` ou `allow_binary: true`. Or Hermeto 0.64.0 déclare `allow_binary` déprécié (PH4 :
    « The 'allow_binary' field is deprecated and will be removed in the next major ver… ») : la façade refuse la forme
    courante par défaut de Hermeto et admet son champ déprécié, ou les trois `:all:`. L'écart SBOM reste nommé ;
  - rejeu 37 : prédictions tenues, écarts au rejeu 36 classés (ordre d'arrivée, réseau de yarn, aléas connus de l'oracle) ;
    MT-403 bundler y a joué à vide (403 en dernier) ; contrôle de 20 passages par binaire : ce mode existe aussi avec le
    binaire d'avant la décision (1 et 3 fois sur 20), la garde joue aux autres passages ; PH7 : chez Hermeto, le filtre des
    trois `:all:` retient les 330 roues, comme `allow_binary: true` ;
  - réalisation validée par le propriétaire (« Je valide », relevé 2026-12-11T11:53:43Z), choix de session (demande mêlée
    refusée ; bundler lu de même, avec ses deux changements neufs) et prix (`binary: {}` refusé) compris.
- **Constat du 2026-12-18 (rejeu 40)** : le pip du système est 26.1.2 depuis la mise à niveau de la distribution du 15/12 (15:50:25, heure
  du journal dpkg). Il est donc admis, et le témoin PW2 (`CLOSURE_PYTHON=/usr/bin/python3`, refus attendu d'un pip qui n'est
  pas 26) passe : il a perdu sa cible. La porte elle-même n'a pas changé.

## bundler par le vrai gem (2026-12-11, validé : « Je valide », 2026-12-11T15:59:35Z)

- **Décisions** : « bundler à sec (Reco.) » (chapitre ouvert) ; « Nexus recréé (Reco.) » (phase 3, 2026-12-11T13:08:57Z) ;
  D-B1 « (a) gem fetch (Reco.) » (13:58:25Z) ; « 1re seule puis groupes (Reco.) » et « Corriger dans ce rejeu (Reco.) »
  (14:08:07Z). Détail : [cadrage-bundler-binaire.md](cadrage-bundler-binaire.md) et
  [verdicts-bundler-binaire.md](verdicts-bundler-binaire.md), tests `8e36eb10`, code `fb5ea33b` et `744364a3`, rejeu 38
  (`caa73a08`).
- **En vigueur** :
  - closure lit `Gemfile.lock` comme avant (lecteur, portes de la liste relue, règle Q8 des digests) ; le vrai `gem`
    (rubygems 4.0 depuis la réouverture du 18/12, 3.6 avant) télécharge les gems de registre ; `bundle` n'est jamais lancé (il évalue le `Gemfile`, écrit
    `.bundle/config` dans les sources et change de version avant de lire le verrou) ; entrées git au vrai git, `local`
    inchangées ;
  - portes avant `gem` : nom, version et plateforme par expressions fermées (aucun argument ne commence par `-`), adresse
    `https` en `downloads/<nom>-<version>[-<plateforme>].gem`, sans requête, fragment, identifiants, blanc ni caractère de
    contrôle ;
  - `gem fetch <nom>:<version>… --platform <p> --no-suggestions --config-file <gemrc>`, une invocation par couple (source,
    plateforme), en série ; le gemrc (0600) porte la seule source, et sous mandataire les identifiants échappés octet par
    octet (« + » compris) ; les sources ne sont jamais en argument ; sous mandataire, une entrée `rubygems.org` a pour source
    le préfixe du mandataire, jamais `rubygems.org`, même derrière `--cache` ;
  - `gem` : `CLOSURE_GEM` ou `PATH`, `ruby` : `CLOSURE_RUBY` ou `PATH`, résolus (cale de mise refusée) et liés seuls dans un
    dossier neuf, tout le `PATH` ; rubygems 4.0 seul admis (3.6 seul avant le 18/12) ; `/etc/gemrc` présent : refus ; environnement entier (`HOME`,
    `GEM_HOME`, `GEM_PATH`, `GEM_SPEC_CACHE`, `XDG_*` neufs, `LANG=C.UTF-8`, `SSL_CERT_FILE` de l'appelant ; ni `RUBYOPT`,
    ni `GEMRC`, ni `HTTPS_PROXY`), dossier courant vide, 1800 s au plus ;
  - **garde** : sous identifiants, la première invocation porte une seule gem ; ensuite un groupe par plateforme ; après
    tout échec, plus aucune invocation avec les identifiants (« not run with the proxy credentials, after the failure
    of … ») ;
  - après `gem` : seuls les fichiers attendus sont pris (un fichier en trop, comme le repli de plateforme, refuse
    l'invocation) ; closure recontrôle les digests et écrit sous `deps/gem/<fichier>` comme avant ; `closure.json`, SBOM et
    marque inchangés ; refus masqués (URL à « @ » jamais montrée, login et mot de passe remplacés sous toutes leurs formes) ;
  - façade sans `binary` : seules les gems `ruby` du verrou, comme Hermeto (propshaft : 83 au lieu de 86) ; `closure fetch`
    garde toutes les plateformes ; `--cache` non lu pour bundler (noté au journal).
- **Prix et écarts nommés** : voir [verdicts-bundler-binaire.md](verdicts-bundler-binaire.md) et le cadrage (« Écarts nommés
  d'avance », corrections) :
  - **recul** : `gem` suit une redirection absolue vers tout hôte https, sans les identifiants (G4-R2) ; closure garde le
    fichier s'il a le bon digest (X5 `redirige-absolue`, code 0 mesuré). Le client refusait toute redirection hors de la liste
    relue. Une redirection relative fait planter `gem` (échec fermé, sans porte) ;
  - 403 de politique sur une spec `quick/` en cours de groupe : `gem` continue, 156 demandes avec identifiants justes après le
    403 (MT-403q ; prix validé avec la garde) ; un 403 sur `gems/` arrête `gem` (0 demande après) ;
  - environ 10 s de lecture d'index par invocation : propshaft en 47 à 48 s par `diff_fermetures`, contre 0,0 s avant, servi
    par le cache (`resultats/fermetures-35.txt`:57), que `gem` ne lit pas ; sans cache, non mesuré avant ;
  - rejeu complet de 71 min 57 s, 10 min 23 s de plus que le rejeu 37 : mesuré, cause non attribuée (les rejeux 30 à 37 ont
    duré de 40 min 49 s à 61 min 34 s, avec des hausses allant jusqu'à 11 min 19 s d'un rejeu à l'autre) ;
  - **deux gardes indépendantes** : celle de `gem` (`credFailed`, `gem.go`) et celle du client (`denied`, `network.go`) ne se
    voient pas ; un 403 du client sur un autre type de la même demande ne retient pas les invocations de `gem`, et un échec de
    `gem` ne pose pas `denied`. Même chose pour la garde de pip. Non mesuré dans une demande mêlée ;
  - `closure.json` garde l'adresse du verrou (`downloads/<fichier>`) alors que `gem` demande `gems/<fichier>` (même fichier
    chez rubygems.org et le Nexus, sha256 égaux à l'oracle) ;
  - le login paraît dans les messages de `gem` sur un 401 ; closure le remplace dans ses refus ;
  - le refus d'une invocation nomme sa première gem (`gem.go`:438), pas la gem fautive : « Laisser nommé (Reco.) », corrigé
    au prochain changement de l'outil ;
  - plus loin que Hermeto, qui télécharge lui-même (aiohttp) et ne lance Ruby que pour lire le verrou.
- **Restes nommés** : Q7, l'image de prefetch doit porter ruby et rubygems 4.0 (3.6 avant le 18/12) ; identifiants mesurés
  sur le banc seul (le Nexus 3.94.0 de la phase 3 était anonyme) ; versions préliminaires (`prerelease_specs`, absent des
  captures) ; versions de rubygems autres que 4.0.18 (3.6 n'est plus mesurable sur cet hôte) ; réponse sous un blocage du Nexus
  (404, code 2 de `gem`, un seul point de mesure ; refus de closure N) ; défaut de banc : le témoin X5 « redirige-absolue »
  (`banc/konflux_mandataire.sh`:111) laisse en vie son second mandataire, à corriger avec le prochain changement de banc.
- **Choix de session, validés avec le chapitre** : rubygems 3.6 seul (remplacé par 4.0 seul, validé le 18/12) ; `/etc/gemrc` refusé ; `CLOSURE_GEM` et
  `CLOSURE_RUBY`, sinon le `PATH` ; invocations en série ; adresse `downloads/` gardée dans `closure.json` ; porteurs pip des
  témoins du client (`pip-porteur` pour X5, `pip-porteur-15` pour MT-403).
- **Constat du 2026-12-18 (rejeu 40)** : l'hôte porte `ruby-rubygems` 4.0.18 depuis la mise à niveau de la distribution du 15/12 (15:50:28,
  heure du journal dpkg). La porte « rubygems 3.6 seul » le refuse : tous les cas bundler des bancs échouent fermés (même
  refus avec le binaire du rejeu 39). Détail : `verdicts-maven-binaire.md`, rejeu 40.
- **Réouverture du 2026-12-18 (validée : « Je valide (Reco.) », relevé juste après la réponse : 2026-12-18T14:54:12Z)** : « Mesurer rubygems 4.0 » (relevé 13:07:53Z), puis « rubygems 4.0 seul
  (Reco.) » (13:17:38Z). Détail : [cadrage-bundler-binaire.md](cadrage-bundler-binaire.md), sections du 18/12 ; tests
  `7c1af0b5`, code `3def1281`, rejeu 41 (`52e6134a`, code 0) :
  - RG4 : bancs gem (`bundler_binaire`, `gem_temoins` g4 à g7) égaux sur 4.0.18 à leurs lignes de 3.6.7, durées mises à
    part ;
  - TM (magasin TLS de gem, mesuré) : sous closure, gem admet les racines du système par le dossier par défaut d'OpenSSL ;
    le `SSL_CERT_FILE` transmis **s'ajoute** à ces racines, il ne les restreint pas ; le `ssl_ca_cert` posé par
    `rubygems-integration` de Debian ne change rien ;
  - porte : rubygems 4.0 seul (« measured: 4.0.18 ») ; 3.6.7, 3.7.2 et 4.1.0 refusées par les tests ;
  - rejeu 41 : « 43 cas égaux sur 43 », toutes les lignes bundler du rejeu 39 (dont « propshaft installé » par Bundler
    2.5.22 sous rubygems 4.0.18), Maven égal au rejeu 40 ; durée 84 min 43 s (prédite de 60 à 80 min : démentie, cause non
    mesurée) ;
  - prix : un hôte en rubygems 3.6 est désormais refusé (aucun n'est mesuré) ; Bundler 2.5.22 affiche sous rubygems 4.0 des
    avertissements « already initialized constant Gem::Platform::X64_LINUX » (sans effet mesuré).
- **Phase 3 rejouée sous rubygems 4.0 (2026-12-18)** : « Phase 3 bundler 4.0 (Reco.) » (relevé 15:33:38Z). Prédictions
  `222b7141`, avant le passage. Détail : [cadrage-bundler-binaire.md](cadrage-bundler-binaire.md), sections « Phase 3 sous
  rubygems 4.0 ».
  - **Passage 1** (`8ade52dd`) : 179 invocations sur 183. Les 4 échecs (code 2, aucun fichier) tombent pendant un blocage de
    40 s du Nexus, après un échec DNS de `pasta` dans le conteneur (16:25:45Z à 16:25:48Z, cause non établie).
  - **Passage 2** (`resultats/nexus-gem-40-2.txt`) : N4-1 à N4-8 tenues. 183 invocations sur 183 en code 0 ; 163 sur 163 au
    sha256 de `CHECKSUMS`, 183 sur 183 au sha256 de l'oracle ; 14 plateformes ; mêmes 564 chemins capturés qu'en 3.6.7, seul l'index diffère ; BG-2b identique ; environ
    9 s par invocation.
  - **Ce que cela établit** : face au vrai Nexus 3.94.0, `gem fetch` 4.0.18 se comporte comme 3.6.7 sur tout ce que la
    phase 3 mesure. Aucun changement de l'outil, donc pas de rejeu complet.

## yarn 1 par le vrai yarn (2026-12-11, validé : « Je valide », relevé juste après la réponse : 2026-12-14T12:43:12Z)

- **Décisions** : « yarn 1 (Reco.) » (chapitre ouvert, 2026-12-11T16:04:15Z) ; « corepack (Reco.) » (forme d'installation,
  17:09:48Z) ; « closure clone (Reco.) », « Refuser l'ancêtre (Reco.) » et « Forme actuelle (Reco.) » (18:12:01Z). Détail :
  [cadrage-yarn1-binaire.md](cadrage-yarn1-binaire.md) et [verdicts-yarn1-binaire.md](verdicts-yarn1-binaire.md) ; tests
  `a4b7b9bd`, `6dd3549d` et `d571b8dd` ; code `4b78daf9`, `cdeaaf3a` et `7615dbf1` ; rejeu 39 (`1f3ef374`, code 0).
- **En vigueur** (verrou `yarn.lock` v1, dans `closure fetch` comme dans la façade) :
  - partage : les entrées de registre et d'URL `https` sont téléchargées par le vrai yarn 1.22.22 ; les entrées git sont
    clonées par closure comme avant (crochets coupés, commit prouvé), puis `git archive` du commit est placé dans le miroir de
    yarn sous le nom qu'il lit (`<basename>-<commit>`) : yarn ne lance jamais git ; `file:`, `link:` et espaces de travail
    contrôlés dans les sources comme avant ; un paquet sans entrée pour yarn ne lance pas yarn ;
  - portes avant yarn, tout refus arrête le paquet entier : lecture (descripteur en double, verrou en retard), `resolved` du
    registre (`https`, `registry.yarnpkg.com` ou `registry.npmjs.org`) et des URL (règle de npm, complément relu pour le sha1
    seul), liste relue (`f.Net.Check`), noms de miroir en collision, entrée sans empreinte forte après le complément
    (« no strong digest verified »), et **ancêtre** : un dossier ancêtre résolu de la copie qui porte un `package.json` ou un
    `yarn.json` à clé `workspaces` ;
  - copie jetable `<sortie>/.tmp-yarn1` (0700) : `package.json` sans `scripts` et `yarn.lock` du paquet, `package.json` sans
    `scripts` des espaces de travail et dossiers locaux, archives `file:`, à leur place relative ; effacée après ;
  - lancement unique : `<node> <corepack.js> yarn@1.22.22 install --disable-pnp --ignore-engines --no-default-rc
    --non-interactive --frozen-lockfile --ignore-scripts --cache-folder …`, précédé d'une sonde `--version` dans un dossier
    vide (sinon refus de tous les paquets yarn 1) ; node de `FindNode`, corepack de `CLOSURE_COREPACK` (absolu) ou sous le préfixe de node
    (`lib/node_modules/corepack/dist/corepack.js`) ;
    1800 s au plus ;
  - environnement entier : `PATH` réduit au dossier de node, `HOME` neuf, `COREPACK_HOME` de l'appelant (ou son défaut),
    `COREPACK_ENABLE_NETWORK=0` et trois autres `COREPACK_*` forcés, `YARN_IGNORE_PATH`, `YARN_IGNORE_SCRIPTS`,
    `YARN_CACHE_FOLDER`, miroir hors élagage, `NODE_USE_SYSTEM_CA=1`, `SSL_CERT_FILE` de l'appelant s'il est posé ;
  - après yarn, tout ou rien par paquet : `yarn.lock` de la copie inchangé ; chaque fichier du miroir répond à une seule entrée
    attendue (registre par `digest.Verify`, URL par sha1 et complément, git octet pour octet face à l'archive de closure) ;
    fichier en trop ou absent : refus ; puis écriture dans la forme actuelle (`deps/npm`, `deps/npm-url`, `deps/git`), même
    `closure.json`, mêmes SBOM et même pièce E qu'avant ;
  - correction jointe : le refus d'une invocation de `gem` nomme ses gems (les cinq premières, puis leur nombre), et non plus
    la seule première (« Laisser nommé », bundler).
- **Recul possible, non mesuré** : yarn suit les redirections sans la porte de closure. Y12 le montre pour l'URL camelcase
  (`github.com` vers `codeload.github.com`), mais `codeload.github.com` est **dans** la liste relue (`network.go`:23) : aucune
  redirection hors de la liste n'a été mesurée pour yarn 1. Le client de closure les refusait (`network.go`:148) ; seule
  l'adresse du verrou passe maintenant `f.Net.Check`, avant yarn. Si yarn en suivait une, closure garderait le fichier au bon
  digest. Même nature que G4-R2 pour bundler, qui lui est mesuré (X5 `redirige-absolue`).
- **Prix** :
  - tout ou rien par paquet : une entrée refusée fait refuser tout le paquet yarn 1 (avant, seule l'entrée l'était), comme
    npm, pnpm et yarn 2+ ;
  - yarn 1 exige maintenant node, corepack et le réseau ; `--cache` n'est pas lu pour ses entrées, et le journal ne le dit pas (bundler le note) ;
  - une sortie placée sous un monorepo à `workspaces` est refusée, même hors de son motif (remède : placer la sortie ailleurs) ;
  - dépendance git à `prepare` : le paquet est le dépôt brut au commit, pas le résultat de `prepare` puis `yarn pack` (N) ;
  - pas d'égalité au fichier avec `deps/yarn-classic` de Hermeto (forme actuelle gardée) ; `node_modules` extrait dans la
    copie sans servir ;
  - le libellé de gem change les refus de MT-sans bundler (83 gems en une invocation, sans identifiants) et rendait aveugle la
    mesure de MT-403 bundler, corrigée (`4016b231`) et rejouée seule : 403 sur actionpack au journal du
    mandataire, 79 refus tous « Forbidden 403 », 4 gems écrites (`resultats/mandataires-temoins-39b.txt`).
- **Restes nommés** : Q7, l'image de prefetch doit porter un node qui fournit corepack (Node 24 au plus ; corepack n'est plus
  livré avec Node 25 et suivants, à installer et désigner par `CLOSURE_COREPACK`) et yarn 1.22.22 dans `COREPACK_HOME` ;
  fichier git orphelin laissé par `launch` quand le paquet est refusé ; dossier vide laissé par corepack dans `COREPACK_HOME`
  en échec ; même paquet `Flat` et `Yarn1` à la même adresse (N) ; dépendance git à `prepare` reclonée par yarn à la
  construction (N) ; yarn 2+ face à un `package.json` parent (N) ; boucle de `yarn_hotes.py` ; aucun mandataire pour yarn 1,
  comme Hermeto ; `SSL_CERT_FILE` (racines seules ou ajout, non mesuré pour yarn 1).
- **Choix de session, validés avec le chapitre** : yarn 1.22.22 exactement, par `corepack yarn@1.22.22` explicite ; les
  quatre `COREPACK_*` forcés ; `YARN_CACHE_FOLDER` en plus de `--cache-folder` ; `YARN_IGNORE_SCRIPTS` en plus du drapeau ; un
  seul lancement ; `COREPACK_HOME` de l'appelant ou son défaut ; `PATH` sans git ; complément relu de l'URL camelcase donné
  aux deux côtés de `diff_fermetures` (`banc/yarn1-complement.json`) ; mesure de MT-403 bundler corrigée (`4016b231`).

## Maven par le vrai mvn (2026-12-14, validé : « Je valide (Reco.) », relevé juste après la réponse : 2026-12-18T14:54:12Z)

- **Décisions** :
  - « Maven à sec (Reco.) » (chapitre ouvert, 2026-12-14T15:40:06Z) ;
  - « Outil d'origine » et « Mesurer (Reco.) » (16:00:44Z) ;
  - « M-B' vrai mvn (Reco.) » (16:18:53Z).

  Détail : [cadrage-maven-binaire.md](cadrage-maven-binaire.md) et [verdicts-maven-binaire.md](verdicts-maven-binaire.md) ;
  - tests `1a5e929f`, `68c81e41`, `6b1450c8`, `ea389f75` ;
  - code `708b98dc`, `990a72e9`, `3fec290e`, `24ae02db` ;
  - rejeu 40 (`24ae02db`, code 0 ; verdicts `f11c1f0e`) : Maven tenu, mais `diff_fermetures` à 41 sur 43 (bundler arrêté
    à la porte par le rubygems 4.0.18 de l'hôte) ;
  - rejeu 41 (`52e6134a`, avec la porte « rubygems 4.0 seul », code 0) : « 43 cas égaux sur 43 », lignes Maven égales au
    rejeu 40, bundler revenu aux lignes du rejeu 39 (section bundler, réouverture du 18/12).
- **En vigueur** (verrou `lockfile.json` de maven-lockfile, `closure fetch` comme façade `x-maven`) :
  - **partage** : les fichiers `https` du verrou et leurs `.pom` dérivés sont téléchargés par le vrai Maven 3.10, avec
    `maven-dependency-plugin` 3.11.0 épinglé (219 fichiers, liste embarquée, copiés depuis `CLOSURE_MAVEN_PLUGINS` et
    contrôlés). Les entrées Maven de generic et de Gradle restent au client de closure (D1) ;
  - **portes avant mvn** (tout refus arrête le paquet) :
    - règles des entrées (complément relu des `.pom` dérivés, liste relue) ;
    - SHA-256 exigé ;
    - coordonnées simples, égales à l'adresse (ni `${…}`, ni plage, ni `LATEST`, `RELEASE` ou `-SNAPSHOT`) ;
    - un seul dépôt par paquet, base sans `$`, blanc, `<`, `>` ni `&` ;
    - chemins partagés (C13) ;
    - chemin de sortie sans blanc, virgule, `$`, guillemet, barre inverse, accent grave ni caractère de contrôle ;
  - **lancement** : un seul, dans `<sortie>/.tmp-maven` (0700, effacé après), sur un réacteur synthétique écrit par closure
    (exclusion `*:*`, couches de versions, `.mvn` vide), avec :
    - un miroir unique vers la base du verrou, un dépôt local neuf et le greffon en dépôt tail ;
    - les sommes de confiance du verrou, du complément et du greffon (`failIfMissing`), et le filtre de préfixes coupé ;
    - 1800 s au plus ;
  - **environnement entier** :
    - `PATH` = dossiers de `mvn` et de `java`, `/usr/bin` et `/bin` ;
    - `HOME` neuf, `MAVEN_SKIP_RC=1`, `MAVEN_BASEDIR` ;
    - `MAVEN_OPTS=-Duser.home=<HOME neuf>` (défaut trouvé : Java lisait `~/.m2/extensions.xml` de l'utilisateur) ;
    - `JAVA_HOME` s'il est posé ;
    - `mvn` de `CLOSURE_MAVEN` ou du `PATH` (sous un dossier `apache-maven-*`, cale de mise refusée) ;
    - sonde `mvn -v` : Maven 3.10 seul ;
  - **après mvn, tout ou rien** :
    - le dépôt local ne porte que les `.jar` et `.pom` attendus, leurs `.sha1`/`.md5` et `_remote.repositories` ;
    - chaque fichier attendu y est, ou dans la copie du greffon, vérifié par `digest.Verify` ;
    - puis il est écrit dans la forme actuelle (`deps/maven`, mêmes `closure.json`, SBOM et pièce E).
- **Prix** :
  - tout ou rien par paquet ;
  - JDK, Maven 3.10 et les 219 fichiers du greffon dans l'image de prefetch (Q7), en confiance au premier usage, `.asc` non
    vérifiés, version 3.11.0 choisie par la session ;
  - durée de `maven_e2e` : 51 s par mvn contre 18 s par l'ancien client de closure (essai du 14/12) ; au rejeu 40, closure
    23,4 s et l'oracle `fermer.py` 21,9 s, tous deux par le réseau (autre comparaison) ;
  - `SSL_CERT_FILE` n'est plus lu (recul) ;
  - les fichiers servis par le dépôt du greffon (84 sur 1008, 193 sur 1068) gardent l'adresse du verrou dans `closure.json` ;
  - mvn ne décide pas de l'ensemble : closure écrit le projet ;
  - une sortie sous un chemin à blanc ou à virgule est refusée ;
  - un Maven hors d'un dossier `apache-maven-*` est refusé ;
  - le banc `diff_fermetures` donne maintenant le complément aux deux côtés pour `maven_e2e`.
- **Recul possible, non mesuré** : Java suit les redirections sans la porte de closure.
- **Restes nommés** :
  - Q7 et la forme `outils:` du greffon ;
  - `lockFileVersion` 2 jamais mesuré avec mvn ;
  - fusion d'une entrée generic et Maven (N) ;
  - deux paquets Maven à la même adresse (N) ;
  - témoin de MV-4 ;
  - Java 27 seul mesuré, sans porte ;
  - ni mandataire ni identifiants, comme Hermeto ;
  - roues `poetry.lock` par pip (lu, non mesuré ; `uv.lock` mesuré le 2026-12-22, section uv).
- **Choix de session, validés avec le chapitre** :
  - SHA-256 seul, Maven 3.10 seul, un seul dépôt par paquet ;
  - `.mvn` vide dans le projet et dans la sonde ;
  - `--cache` non lu, filtre de préfixes coupé ;
  - complément relu gardé pour les `.pom` dérivés ;
  - forme actuelle `deps/maven` ;
  - porte du chemin de sortie ;
  - livraison du greffon par `CLOSURE_MAVEN_PLUGINS`.

## uv : garder l'existant (décidé le 2026-12-22)

- **Décisions** : « Mesurer uv (Reco.) » (relevé 2026-12-22T23:21:36Z), puis **« Garder l'existant »** (23:28:32Z).
- **En vigueur, outil inchangé** : sdists d'un `uv.lock` par closure, roues par le vrai pip sous `--wheels`, `x-uv` refusé par
  la façade.
- **Écart accepté au principe du 06/12** : pour un `uv.lock`, le binaire d'origine n'est pas uv.
- **Mesuré** (uv 0.13.9 du magasin Nix, Python 3.13.12, `uv-docker`) :
  - uv ne laisse aucun fichier du verrou (0 sur 474 empreintes) : closure ne pourrait rien recontrôler ;
  - il contrôle lui-même l'empreinte, et tire une roue par paquet pour une plateforme (42 sur 431) ;
  - sous `--no-build` seul, il exécute le backend de construction du projet ; `--no-install-project` l'évite ;
  - aucune commande ne se borne à télécharger.
- **État actuel mesuré** : `closure fetch --wheels` y prend 431 roues par pip et 43 sdists, 474 empreintes sur 474.
- **Restes nommés** : roues d'un `poetry.lock` par pip (N) ; façade `x-uv` (décision distincte, non posée) . Le commentaire
  périmé de `internal/hermeto/input.go` est corrigé (2026-12-23).
- Détail et tableau des issues : [cadrage-uv-binaire.md](cadrage-uv-binaire.md).

## Image de prefetch (Q7) : bilan et essai sur l'hôte

Le contenu attendu de l'image, type par type, et les options de Q7 sont dans [bilan-image-prefetch.md](bilan-image-prefetch.md).
**Q7 tranchée le 2026-12-23** (« Sur l'hôte (Reco.) », relevé 2026-12-23T18:55:36Z) : image pour gomod et npm seulement, node et git de Nix avec un verrou
à jour et séparé, Go amont vérifié, construction sur l'hôte sans provenance signée (bilan, section 10). Rien n'est encore construit ainsi.

Essai du 2026-12-23 ([cadrage-image-prefetch.md](cadrage-image-prefetch.md)), pour gomod et npm, sur l'hôte seulement :
- image identique sur deux constructions (`e407e585…`, 221 Mo) ; mêmes fermetures dans l'image et sur l'hôte ;
- closure compilé par Go 1.27.3 (`b338360d…`) passe le rejeu 42, deux bancs rejoués après un disque plein. Remplacé le
  même jour par le binaire de la section suivante, avec lequel l'image refaite donne les mêmes fermetures (`d660ee00…`) ;
- à régler avant un service : nom du dossier des sources (racine du SBOM).

## Binaire en Go 1.27.3, ligne `go 1.27` (décidé le 2026-12-23 ; binaire en vigueur actuel : dernier additif)

- **Décision** : « Moderniser closure ». Détail : [cadrage-modernisation.md](cadrage-modernisation.md).
- **En vigueur jusqu'au 2026-12-23, remplacé par `c32c4143…` (section suivante)** : `8b5cb91bbc208eff92b49aeff19fad83e61d5f45b2b2c4652c8e1a8b7af44759`, à la place de `e282a404…`. Aucune ligne de code ne change,
  commentaire mis à part.
- **Compilation** : `env -u GOROOT GOTOOLCHAIN=local CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod <go 1.27.3> build -trimpath -buildvcs=false
  -ldflags='-s -w -buildid=' ./cmd/closure` ; la chaîne des bancs est dans `banc/go_closure.sh`.
- **Effet mesuré** : aucun ancien réglage embarqué ; un serveur qui ne signe qu'en SHA-1 est refusé (il était accepté).
- **Rejeu 43** égal au rejeu 41, aux aléas connus près.
- **Restes** : dernier correctif de Go à choisir avant toute signature ; vrai Nexus et cluster non rejoués avec ce binaire.

**Additif du 2026-12-23T14:18:04Z (revue de l'ADR 0009)** : [revue-adr-0009.md](revue-adr-0009.md). Les SBOM deb et rpm de closure se lisent dans Grype sans
remonter d'avis (défaut, non corrigé). « Base de Grype absente du poste » ([verdicts-prototype.md](verdicts-prototype.md), section 4) est périmé : une base
valide est dans le banc des fermetures. N-yarn4 est tenu. P-consommateurs et N-mutations restent non joués. *(Additif du 2026-12-25 : P-consommateurs joué pour deb et rpm, voir le dernier additif de ce fichier.)*

## SBOM deb et rpm lisibles par les scanners (décidé et validé le 2026-12-23, écrit le 2026-12-23T16:02:14Z)

**Décision** : « Corriger d'abord les deux défauts ». Cadrage et verdicts : [cadrage-noms-sbom.md](cadrage-noms-sbom.md).

- **En vigueur jusqu'au rejeu 45** : binaire `4d7f35bbfeb567336c39bb3c4bfce03ed0188dfe36b1df1b786ad63b76618a2c`, à la place de `8b5cb91b…`. Même compilation.
- **Noms** deb et rpm sans espace de noms ; **deb** : `distro=debian-13`, lu dans l'`InRelease`, et `upstream` ; **rpm** : `upstream` dans les SBOM propres,
  PURL de Hermeto dans la façade ; **racine SPDX** : `<dossier> (sources)`.
- **Effet mesuré** face aux paquets installés lus par syft : deb 410 failles sur 410 ; rpm 634 sur 634 avec `--distro`, 582 par la façade.
- **Rejeu 44** égal au rejeu 43, aux aléas connus près.
- **Cinq choix validés** par le propriétaire le 2026-12-23T18:22:01Z (« Valide » ; cadrage, dernière section).
- **Restes** : rpm sans `--distro` ne remonte rien, et le dit.

**Additif du 2026-12-23T16:43:51Z, « Oui corrige tout » : tous les dépôts deb** (cadrage, « tous les dépôts »). Jusqu'à `4d7f35bb`, closure **refusait** tout paquet de `-security`, `-updates` et
`-backports` (index `.xz` seul) : les verdicts deb antérieurs ne valent que pour un verrou au seul dépôt principal. Corrigé dans
`c32c414306250cdb99ff66871fcd7ef0f7a8ef1371a03d9ee6a9e2a9d5a97d92`, **binaire en vigueur du 2026-12-23T18:03:44Z au 2026-12-23T21:43:30Z** (remplacé par `a1f65bbb…`, dernier additif) : rejeu 45 égal au 44, aux aléas connus près. Mesuré face à la référence : Debian 13 à cinq dépôts 269 sur 269, Debian 12 à quatre 187 sur 187, Ubuntu 24.04 à trois 231 sur 231, sid 31 sur 31 et testing 8 sur 8.
**Reste** : backports sans le dépôt principal dans le même verrou, distribution inconnue et nommée.

**Additif du 2026-12-23T19:41:41Z : ADR 0009 accepté** (« Accepter avec ses réserves (Reco.) »). closure est l'outil retenu pour remplacer Hermeto. La section 2, « à trancher », est donc tranchée. Hermeto 0.64.0 reste en service jusqu'à un
pod d'essai réussi. Réserves et travail restant : [ADR 0009](../../../docs/adr/0009-remplacant-hermeto-go.md).

**Additif du 2026-12-23T20:01:39Z : deux des trois retouches sont codées, aucune n'est en vigueur** ([cadrage-trois-retouches.md](cadrage-trois-retouches.md)) : liste SPDX 3.29.0 et relation `PROVIDED_DEPENDENCY_OF`.
Le code du dépôt est donc en avance sur le binaire : `c32c4143…` reste en vigueur jusqu'au rejeu complet, après le passage à Go 1.27.5.

**Additif du 2026-12-23T20:11:07Z : les trois retouches sont codées, le rejeu manque.** Candidat `a1f65bbb…`, compilé par Go 1.27.5 (`banc/go_closure.sh`). En vigueur : toujours `c32c4143…`.

**Additif du 2026-12-23T21:43:30Z : `a1f65bbb128ff760af857ad50aa2e91f40cc1e4cf89eced30770fce62edc5be8` est le binaire en vigueur**, à la place de `c32c4143…`. Rejeu 46 égal au 45, aux aléas connus près
([cadrage-trois-retouches.md](cadrage-trois-retouches.md), dernière section). Il porte les trois retouches : liste SPDX 3.29.0, `PROVIDED_DEPENDENCY_OF` pour Maven, Go 1.27.5. Code du dépôt et binaire sont de nouveau
alignés. Le `go` que closure exécute pour gomod reste 1.27.3 dans les bancs. **À refaire** : l'essai d'image, qui vaut pour `c32c4143…`.

**Additif du 2026-12-23T22:02:07Z : image de prefetch prête sur l'hôte, avec `a1f65bbb…` et son propre verrou Nix à jour** ([cadrage-image-prefetch.md](cadrage-image-prefetch.md), dernière partie). gomod et npm seulement ; mêmes fermetures dans l'image et
sur l'hôte. Ni publiée, ni signée, ni essayée dans un pod. L'essai « à refaire » de l'additif précédent est fait.

- **Additif du 2026-12-23 : pod d'essai préparé à sec** (demande du propriétaire, « Préparer à sec (Reco.) », relevé 2026-12-23T22:14:30Z). Tâche, pod et banc écrits ; rien dans le cluster, qui est éteint, ni dans Zot.
  Joué sur l'hôte dans l'image `92150d07` : arbre `477d248847277f66`, racine `sample-app` ; l'assemblage de `preparer-deb` donne les mêmes entrées qu'avec une fermeture de Hermeto (brique 03, relue de Zot le 01/12).
  PC-4 démentie (référence mal choisie). Voir [cadrage-pod-closure.md](cadrage-pod-closure.md).

- **Additif du 2026-12-23 : état du cluster relevé, admission à blanc tenue** (« Allumer et relever (Reco.) », relevé 2026-12-23T22:27:04Z). Le pod d'essai et son volume sont admis par le serveur, cinq témoins fautifs refusés ; rien n'a été créé.
  Les règles de `durcissement.yaml` sont en `Deny` en service. Restent, chacun sur accord : publier l'image dans Zot, puis lancer le pod.

- **Additif du 2026-12-23 : image de closure publiée dans Zot** (« Publier l'image (Reco.) », 2026-12-23T22:34:49Z), `plateforme/outils-prefetch-closure@sha256:92150d07…`, relue blob par blob, sans tag ni signature. Hermeto reste en
  service. Restent : choisir `closure fetch` ou la façade, puis lancer le pod, sur accord.

- **Additif du 2026-12-23 : pod d'essai réussi dans le cluster** (« Lancer en natif (Reco.) », 2026-12-23T22:44:06Z), sur la vraie forge et avec l'image de Zot : mêmes octets que sur l'hôte. E-4 démentie : 8 paquets DNS refusés
  pendant les dix premières secondes, le temps que Cilium identifie le pod. Pod et volume supprimés, VM éteintes. Hermeto reste en service. Voir [cadrage-pod-closure.md](cadrage-pod-closure.md).

- **Additif du 2026-12-23 : étape du pod d'essai close** (« Clore avec réserve (Reco.) », relevé 2026-12-23T22:49:36Z). Réserve : refus DNS au démarrage, cause déduite, à revérifier au prochain pod.
- **Additif du 2026-12-23T23:22:44Z : avis de l'image triés** (« Trier les avis (Reco.) »). Base Grype du 23/12, 168 avis dont 45 que Grype taisait à cause des noms Nix, aucun KEV. 25 atteints ou non écartés, plus CVE-2026-120664 : la demande échoue, sans
  fermeture fausse. Reste ajouté : `publier-fermeture` devra refuser un `refused` non vide.
  **Tri validé par le propriétaire** (« Valider le tri (Reco.) », relevé 2026-12-23T23:35:00Z) ; rien n'est signé, la signature se demande à part. Détail : [cadrage-tri-avis.md](cadrage-tri-avis.md).
- **Additif du 2026-12-23T23:39:48Z : signature de `prefetch-gomod` répétée** avec des clés jetables, sans écart. On signe la tâche qui épingle l'image, pas l'image. La vraie signature attend l'accord du propriétaire : [cadrage-signature-tache.md](cadrage-signature-tache.md).
- **Additif du 2026-12-24T09:01:24Z : `prefetch-gomod` par closure signée** avec la clé des tâches (accord du propriétaire : « 1 », « Signer la tâche (Reco.) »), sur l'hôte seulement : `pod/prefetch-gomod.closure.signee.yaml`. Ni bundle publié, ni liste revue, ni cluster ;
  Hermeto reste en service. À signer de nouveau si le script ou l'image change. Détail : [cadrage-signature-tache.md](cadrage-signature-tache.md).
- **Additif du 2026-12-24T09:07:27Z : `publier-fermeture`, version 2 déjà signée le 26/11, convient à closure**, mesuré à sec : publication reproductible, entrées deb et rpm et binaire de la voie image égaux à ceux de Hermeto. Elle n'a pas de garde contre
  une fermeture avec refus, son bundle n'est pas dans la liste revue, et l'y inscrire l'admettrait pour toute fermeture. Garde ou non, et publication des trois fichiers de closure : au propriétaire. Détail : [cadrage-publier-fermeture.md](cadrage-publier-fermeture.md).
- **Additif du 2026-12-24T09:21:07Z : `publier-fermeture` version 3, avec la garde** (« Ajouter la garde (Reco.) »), prête à sec : `pod/publier-fermeture.closure.yaml`, version 2 plus une ligne qui refuse une fermeture avec refus. Jouée avec la vraie image d'outils, 0 écart.
  Ni signée, ni essayée dans le cluster ; le pod d'essai attend un accord. Détail : [cadrage-publier-fermeture.md](cadrage-publier-fermeture.md).
- **Additif du 2026-12-25 : `publier-fermeture` version 3 essayée dans le cluster** (« Lancer les pods (Reco.) »), de 10:26:11Z à 10:26:53Z, 0 écart. `prefetch-gomod` redonne les octets du 23/12, sans refus DNS cette fois ; la garde refuse la fermeture avec refus sans rien envoyer à Zot ;
  la fermeture saine est publiée au digest prédit `7959d4bb…`, sans tag, dans `builds/fermetures/essai`. Pods simples, hors de Tekton. La version 3 n'est ni signée, ni en bundle, ni dans la liste revue. Détail : [cadrage-publier-fermeture.md](cadrage-publier-fermeture.md).
  Signature répétée le même jour avec des clés jetables, 0 écart ; **signée** à 11:06:06Z sur accord (« 1 »), sur l'hôte seulement : `pod/publier-fermeture.closure.signee.yaml`. Ni bundle publié, ni liste revue.
- **Additif du 2026-12-25T11:10:13Z : passage par Tekton préparé à sec.** Pipeline `prefetch-sources-sample-app` de closure (gabarit de la brique 06, trois valeurs changées) et trois bundles, répétés avec des clés jetables et un Zot jetable, 0 écart. La vraie signature de la pipeline attend un accord ;
  rien dans le vrai Zot ni dans le cluster. Détail : [cadrage-tekton.md](cadrage-tekton.md).
- **Additif du 2026-12-25T12:19:08Z : pipeline d'essai signée** par la clé des tâches (« 1 »), 53 contrôles, 0 écart ; bundle prévu `b55e2cca…`, ni publié ni en service.
- **Additif du 2026-12-25T12:29:58Z : essai dans le cluster préparé sur l'hôte** (`tekton_cluster.sh hote`, 31 contrôles, 0 écart). Restent à l'accord l'allumage, le descellement d'OpenBao (sans lui, ni signature de Chains ni horodatage), la poussée des trois bundles et le PipelineRun.
- **Additif du 2026-12-25T12:55:18Z : closure a tourné dans Tekton** (« 1 », option A). Trois bundles publiés au tag `closure` ; run `closure-prefetch-1` réussi, signatures vérifiées par Tekton, fermeture `7959d4bb…` identique à celle du pod, provenance signée par Chains et horodatée. 0 écart, après correction d'un contrôle trop large au relevé. **Hors service** : ni liste revue ni brique consommatrice. Détail : [cadrage-tekton.md](cadrage-tekton.md).
- **Additif du 2026-12-25T14:30:56Z : consommateurs 05 et 06, à sec.** Avec le Go 1.26.10 du service, les entrées de deb et de rpm sont les mêmes avec closure et avec Hermeto. La porte refuse une fermeture de closure aujourd'hui, et l'accepterait avec ses deux digests dans la liste revue, sans changer sa règle. Essai dans le cluster prêt, non joué. Détail : [cadrage-consommateurs.md](cadrage-consommateurs.md).
- **Additif du 2026-12-25T20:00:58Z : consommateurs 05 et 06, dans le cluster** (« 1 »). Avec la fermeture de closure, les tâches en service construisent le deb `17cc214b…` et le rpm `07b7bd6f…`, identiques au bit près à ceux déjà publiés. 0 écart, rien d'écrit dans Zot, objets retirés. P-consommateurs est tenu pour le cas positif en deb et en rpm ; la voie image (08) ne l'est qu'à sec. Restent la publication avec closure, le passage de la porte (liste revue) et l'image de la 08. closure reste **hors service**.
- **Additif du 2026-12-25T20:16:33Z : publication avec closure préparée à sec** ([cadrage-suite.md](cadrage-suite.md), 49 contrôles, 0 écart). Deux pipelines d'essai non signées et un correctif de la liste revue non appliqué, dans `suite/`. Avec ce correctif, `porte.rego` juge closure comme Hermeto, pour le deb et pour l'image. Voie image à sec : l'image en service `f5e6bcb0…` est retrouvée au bit près. Restent à l'accord : signatures, bundles, essai dans le cluster ; l'inscription dans la liste revue est une décision à part.
- **Additif du 2026-12-25T21:32:50Z : deb et rpm publiés avec closure, puis jugés** (« 1 », [cadrage-publication.md](cadrage-publication.md)). Pipelines signées, bundles publiés, deux runs réussis : digests `17cc214b…` et `07b7bd6f…`, ceux du service, dans des dépôts d'essai ; signés par Chains et horodatés. `ec validate image` avec la politique en service et une copie corrigée de la liste : aucun refus. Avec la liste en service, le deb est refusé sur `porte.fermeture_plateforme` seul. **closure reste hors service** : l'inscription dans la liste revue est la décision qui reste.
- **Additif du 2026-12-25T23:34:50Z : N-mutations joué, non tenu** ([cadrage-mutations.md](cadrage-mutations.md)). 306 refus sur 942 (32,5 %) sont tenus par les essais unitaires ou par les lecteurs, bancs de récupération non joués. 59 survivants sensibles n'ont aucune trace dans les journaux. Code et binaire inchangés (`a1f65bbb…`).
- **Additif du 2026-12-26T10:25:34Z : essais des refus sensibles** ([cadrage-mutations.md](cadrage-mutations.md)). 55 des 59 sont tenus, les 4 autres ne s'atteignent pas (lu). Total : 362 refus sur 942. N-mutations reste non tenu. Code et binaire inchangés (`a1f65bbb…`), rejeu complet non joué.
- **Additif du 2026-12-26T11:27:10Z : refus atteints sans effet** ([cadrage-mutations.md](cadrage-mutations.md)). 25 des 39 sont tenus par de nouveaux essais ; les 14 autres ne changent que le texte, ou rien. Total : 387 refus sur 942, N-mutations reste non tenu. Un défaut mineur trouvé, non corrigé : un `contentHash` NuGet avec quatre retours à la ligne est lu, alors que Python le refuse ; l'empreinte reste vérifiée. Code et binaire inchangés (`a1f65bbb…`), rejeu complet non joué.
- **Additif du 2026-12-26T12:50:54Z : 75 refus de plus tenus** ([cadrage-mutations.md](cadrage-mutations.md)), dans les lecteurs deb, rpm, git, les empreintes et l'environnement de construction. Total : 462 refus sur 942, N-mutations reste non tenu. Deux défauts mineurs de plus, non corrigés : closure plante, au lieu de refuser, sur un rpm fabriqué dont un index de dossier dépasse 2^63 ; la taille d'une ligne de `Release` Debian est lue trop largement (`12abc` vaut 12), le sha256 restant vérifié. Code et binaire inchangés (`a1f65bbb…`), rejeu complet non joué.
- **Additif du 2026-12-26T13:27:41Z : 73 refus de plus tenus** ([cadrage-mutations.md](cadrage-mutations.md)), dans les lecteurs `xz`, SQLite, JSON, TOML, XML et YAML. Total : 535 refus sur 942, N-mutations reste non tenu. Quatre défauts mineurs de plus, non corrigés, soit sept en tout : closure plante sur une base SQLite fabriquée ; elle lit un arbre SQLite que SQLite refuse (page intérieure vide, ou trop de niveaux) ; son décodeur `xz` accepte une suite de blocs que xz refuse ; il peut refuser à tort un flux `xz` correct de plus de 4 Gio. Code et binaire inchangés (`a1f65bbb…`), rejeu complet non joué.
- **Additif du 2026-12-26T14:42:31Z : 56 refus de plus tenus** ([cadrage-mutations.md](cadrage-mutations.md)), dans les lecteurs de verrous. Total : 591 refus sur 942, N-mutations reste non tenu. Trois défauts mineurs de plus, non corrigés, soit dix en tout : des dépendances maven, puis NuGet, d'un mauvais type sont ignorées sans un mot ; quelques champs secondaires d'un mauvais type sont lus comme absents ou vides. Aucun verrou des corpus n'a cette forme. Code et binaire inchangés (`a1f65bbb…`), rejeu complet non joué.
- **Additif du 2026-12-26T15:38:44Z : 37 refus de plus tenus** ([cadrage-mutations.md](cadrage-mutations.md)), dans la façade Hermeto. Total : 629 refus sur 942, N-mutations reste non tenu. Quatre défauts de plus, non corrigés, soit quatorze en tout. **Le plus sérieux, que la session recommande de corriger avant d'employer la façade Hermeto pour des rpm** (les tâches signées appellent `closure fetch`, pas la façade) : `options.dnf.<dépôt>.baseurl` donné dans la requête remplace dans `hermeto.repo` l'adresse locale de la fermeture, là où Hermeto écrit toujours la sienne. Les trois autres : une valeur `options.dnf` sur plusieurs lignes ajoute des options à `hermeto.repo` ; une section `options.dnf.<dépôt>` ou un champ de `.build-config.json` d'un mauvais type est ignoré. Code et binaire inchangés (`a1f65bbb…`), rejeu complet non joué.
- **Additif du 2026-12-26T18:04:13Z : 62 refus de plus tenus** ([cadrage-mutations.md](cadrage-mutations.md)), dans le cœur de closure et ses mandataires, essayés avec un faux réseau. Total : 691 refus sur 942, N-mutations reste non tenu. Deux défauts mineurs de plus, non corrigés, soit seize en tout : un `filename` absent de l'index PyPI laisse entrer une roue sans `--wheels` (`before.go`:499, empreinte toujours exigée) ; un réglage posé dans les sources est accepté si elles sont la racine `/` (`closure/settings.go`:107). Le code et le binaire n'ont pas changé, rejeu complet non joué.
- **Additif du 2026-12-26T19:21:23Z : 110 refus de plus tenus** ([cadrage-mutations.md](cadrage-mutations.md)), dont 108 des 138 autour des gestionnaires et de git, essayés avec de faux outils. Total : 801 refus sur 942 (85,0 %), N-mutations reste non tenu. Un défaut mineur de plus, non corrigé, soit dix-sept en tout : si une archive npm vérifiée ne peut pas être inscrite, celles déjà inscrites du paquet refusé restent comptées comme récupérées (`npm.go`:687 ; le lancement échoue quand même). Le code et le binaire n'ont pas changé, rejeu complet non joué.
- **Additif du 2026-12-26T20:12:38Z : les dix-sept défauts sont corrigés, dans un candidat** (« Corrige les dix-sept défauts », [cadrage-dix-sept-defauts.md](cadrage-dix-sept-defauts.md)). S'y ajoutent les modules d'un paquet go ou yarn 2+ refusé, qui manquaient au SBOM : ils y restent, refusés avec la raison du paquet. Candidat `da50a7cc…` : bancs légers sans écart avec le binaire en vigueur (lecteurs, fermetures deb et rpm, témoins), N-mutations à 822 refus sur 962 (85,4 %), toujours non tenu, aucun perdu. **`a1f65bbb…` reste en vigueur** : le rejeu complet exige 80 Go libres (52 le 26/12), et l'image et les tâches signées portent l'ancien binaire.
- **Additif du 2026-12-27T11:40:15Z : `da50a7cc3077ff8606faff275c2b1a2b52175a098db8ce49cbf57499797889f9` est le binaire en vigueur**, à la place de `a1f65bbb…`. Rejeu 47 égal au 46, aux aléas et aux refus nommés par module près ([cadrage-dix-sept-defauts.md](cadrage-dix-sept-defauts.md), dernière section). Il porte les dix-sept corrections. L'image publiée et les tâches signées portent toujours `a1f65bbb…` : nouvelle image et nouvelles signatures à décider. N-mutations reste non tenu (822 sur 962), Hermeto 0.64.0 reste en service.
- **Additif du 2026-12-27T12:27:52Z : nouvelle image de prefetch prête sur l'hôte, avec `da50a7cc…`** ([cadrage-image-prefetch.md](cadrage-image-prefetch.md), dernière section) : `sha256:6f9359b1…`, ID-1 à ID-9 tenues. Même verrou Nix ; seule la couche de closure change face à l'image publiée. Ni publiée, ni signée, ni essayée dans un pod.
- **Additif du 2026-12-28T16:42:04Z : image, tâche et pipeline passées à `da50a7cc…`, essai Tekton réussi** ([cadrage-tekton.md](cadrage-tekton.md), dernière section). Image `6f9359b1…` publiée et essayée en pod le 27/12 ; tâche `prefetch-gomod` et pipeline signées le 27/12 ; bundles `6a97118d…` et `c8a081d2…` publiés au tag `closure-da50a7cc` le 28/12 ; run `closure-prefetch-2` signé, horodaté, de provenance conforme. Une prédiction sur neuf démentie, sans effet sur l'essai (T2-8). closure reste **hors service** : liste revue et pipeline de service inchangées, Hermeto 0.64.0 en service.
- **Additif du 2026-12-28T16:57:49Z : mise en service préparée à sec, non décidée** ([cadrage-mise-en-service.md](cadrage-mise-en-service.md)), 72 contrôles, 0 écart. Le correctif de la liste revue propose `6a97118d…` à la place de `fc02f34e…` ; il n'est pas appliqué. Deux décisions au propriétaire, dans cet ordre : accepter closure à la porte, puis basculer les fermetures de service. closure reste **hors service**.
- **Additif du 2026-12-28T20:05:42Z : closure inscrite dans la liste revue du dépôt, pas posée** (« Oui », [cadrage-mise-en-service.md](cadrage-mise-en-service.md), dernière section). Commit `4d10f2b7` de la branche principale : `prefetch-gomod@6a97118d…` et `publier-fermeture@0765bf98…` ajoutées, empreinte `1dbe9f5bb4c0e1c6`. La porte du cluster garde la liste `f09d666e` : elle refuserait encore une fermeture de closure pour le deb et l'image. closure reste **hors service**.
- **Additif du 2026-12-28T20:15:22Z : pose de la liste revue préparée à sec, non jouée** ([cadrage-pose-liste.md](cadrage-pose-liste.md)). `banc/pose_liste.sh` : témoins, patch refusé si la liste a changé, retour automatique si le deb ou l'image en service ne sont plus jugés comme avant. Répétition sans cluster : 25 contrôles, 0 écart. La pose demande un accord ; closure reste **hors service**.
- **Additif du 2026-12-28T20:53:38Z : liste revue posée dans le cluster** (« Oui, la poser après l'essai de l'autre session », [cadrage-pose-liste.md](cadrage-pose-liste.md), dernière section). Liste `1dbe9f5bb4c0e1c6` depuis 20:46:22Z ; PL-1 à PL-8 tenues, PL-8 au second passage. **La porte accepte closure** ; deb et image en service jugés comme avant. Aucune bascule : closure reste **hors service**, Hermeto est en service.
