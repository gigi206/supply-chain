# Bilan : ce que l'image de prefetch doit contenir, et options de Q7

**Additif du 2026-12-23** : l'essai de la section 7 a été joué sur l'hôte et il est concluant ([cadrage-image-prefetch.md](cadrage-image-prefetch.md)).
Le npm livré avec node 22.22.2, noté N ci-dessous, est 10.9.7 : admis. Q7 reste ouverte. closure est
depuis compilé par Go 1.27.3 (section 5, [cadrage-modernisation.md](cadrage-modernisation.md)). Le texte ci-dessous n'est pas retouché.

Écrit le 2026-12-22T23:45:10Z, à sec, sur la demande du propriétaire (« Bilan et Q7 »). Rien n'a été construit, installé ni signé.
Ce document prépare la revue de l'ADR 0009, qui reste **Proposé**. Il pose les options de Q7 et ne les tranche pas.

**Q7** (6 décembre, « Laisser ouverte ») : qui construit l'image du binaire, la chaîne de la plateforme ou Nix, et d'où vient
la chaîne Go. Depuis que closure lance les vrais binaires d'origine, l'image doit aussi porter ces binaires.

**Hors périmètre** : les images de construction hors réseau (Gradle, CMake, conan, meson, dnf, apt) et la tâche
`prefetch-gomod` en service, qui n'est pas touchée.

Marques : **N** = non mesuré ; **déduit** = tiré d'une lecture, sans essai.

## 1. Ce que closure lance, type par type

Fichiers cités : `fermeture/internal/closure/`. « Mesuré » : versions du rejeu 41 ou des bancs du chapitre.

| Type | Binaire lancé, et comment il est trouvé | Versions admises par le code | Mesuré |
|---|---|---|---|
| gomod | `go`, par le `PATH` | pas de version fixe ; `GOTOOLCHAIN=local` (gomod.go:407) : go refuse un projet dont la ligne `go` dépasse sa version | 1.27.3 et 1.26.10 |
| npm | `node`, par le `PATH` ; npm par `CLOSURE_NPM_CLI` ou à côté de node | npm 10 et node 22 seulement (npm.go:765, 771) | 10.9.4 et 22.22.0 |
| yarn 1 | `node` et corepack, par `CLOSURE_COREPACK` ou à côté de node | yarn 1.22.22 seulement, déjà présent dans `COREPACK_HOME` (yarn1.go:423) | corepack 0.34.0 |
| yarn 2+ | `yarn`, par le `PATH` (lanceur de corepack) | yarn 4, à la version exacte du `packageManager` du projet (yarn.go:249, 443) | 4.18.0 |
| pnpm | `pnpm`, par `CLOSURE_PNPM` ou le `PATH` | aucune porte de version, seule la forme du numéro est contrôlée (pnpm.go:143) | 12.26.0 |
| cargo | `cargo`, par `CLOSURE_CARGO` ou le `PATH` | aucune porte de version ; lanceur rustup ou mise refusé (cargo.go:51, 76) | 1.99.1 |
| pip | `python3`, par `CLOSURE_PYTHON` ou le `PATH` | pip 26 seulement (pip.go:229) | pip 26.0.1, Python 3.13.12 |
| bundler | `gem` et `ruby`, par `CLOSURE_GEM` et `CLOSURE_RUBY` ou le `PATH` | rubygems 4.0 seulement (gem.go:286) ; refus si `/etc/gemrc` existe (gem.go:254) | rubygems 4.0.18, ruby 3.3.8 |
| Maven | `mvn`, par `CLOSURE_MAVEN` ou le `PATH`, dans un dossier `apache-maven-*` (maven.go:369) ; Java par `JAVA_HOME` ou le `PATH` | Maven 3.10 seulement (maven.go:405) ; aucune porte sur Java | 3.10.2, Java 27 |
| Maven, greffon | maven-dependency-plugin 3.11.0 et ses dépendances, par `CLOSURE_MAVEN_PLUGINS` | 219 fichiers, chacun à l'empreinte de la liste épinglée (maven.go:231, 238) | dépôt du 14 décembre |
| dépendances git | `/usr/bin/git` ou `CLOSURE_GIT`, jamais le `PATH` (git.go:33) | aucune porte de version | git de l'hôte |
| uv | aucun pour les sdists ; les roues, avec `--wheels`, passent par le vrai pip | comme pip | comme pip |
| generic, rpm, deb | aucun : closure télécharge lui-même | | |

Liste contrôlée sur tous les lancements de programmes du code hors tests (`exec.Command`, `exec.LookPath`) : tous sont dans
`internal/closure/`, et aucun autre programme n'apparaît. La façade Hermeto et la préparation de l'environnement n'en lancent pas.

Il faut ajouter les autorités de certification et un `/bin/sh` avec ses commandes de base. npm, git et Maven reçoivent
`/usr/bin:/bin` dans leur `PATH` (npm.go:135, git.go:103, maven.go:264).

**Lecture à confirmer.** Plusieurs textes validés disent « une chaîne Go par ligne `go` » (D-G1 de cadrage-gomod-binaire.md,
verdicts-gomod-binaire.md). Une seule chaîne semble suffire, si elle est au moins égale à la plus haute ligne `go` des projets :
- **mesuré sur cinq projets** avec la seule 1.27.3 (`banc/rejeu_final.sh`:15) : sample-app (ligne 1.24), yq et go-containerregistry
  (1.26.0), oras (1.26.7) et chains (1.27.3), joués par `banc/diff_fermetures.py`:68-69 et 88-89 et par le rejeu ;
- **déduit** pour les autres projets. Les textes validés ne sont pas retouchés.

## 2. L'image en service aujourd'hui

D'après le dépôt ; le cluster n'a pas été relu.

`poc/bricks/03-deps-closure/Dockerfile.prefetch`, construite par `prefetch.sh image` :
- **lieu** : l'hôte, avec un BuildKit sans root, sans réseau pendant la construction. Ce n'est donc pas une tâche Tekton ;
- **base** : aucune (`FROM scratch`). Python, git et les autorités viennent du nixpkgs épinglé du banc Nix (25.11, daté du
  1er juillet 2026), avec un busybox statique ;
- **Go** : 1.26.10, archive amont `golang.org/toolchain`, somme contrôlée par sum.golang.org ;
- **Hermeto** : 0.64.0, dans un environnement Python installé par empreintes ;
- **mesuré** : 198 Mo, deux constructions au même digest (`68e0ae70…`).

**Quatre tâches signées utilisent ce même digest**, et deux seulement lancent Hermeto :

| Tâche | Ce qu'elle prend dans l'image |
|---|---|
| `prefetch-gomod` version 1 (briques 03 et 08) | git, go, Hermeto pour gomod |
| `prefetch-gomod` version 2 (brique 06) | git, go, Hermeto pour gomod et npm, et **un script Python** qui contrôle le verrou npm avant Hermeto |
| `preparer-deb` (06) et `preparer-rpm` (05) | git, go et python3, sans Hermeto |

`prefetch-deb`, `prefetch-rpm` et `prefetch-racine-rpm` ont leurs propres images et ne lancent pas Hermeto : Q7 ne les touche pas.

**Conséquences pour closure** :
- **node et npm sont à ajouter** : Hermeto n'en a pas besoin, closure lance le vrai npm ;
- **Hermeto et son environnement Python peuvent sortir, pas python3** : le contrôle du verrou npm et les deux tâches `preparer-*` s'en
  servent. Ce python3 ne servirait pas à closure : son pip (25.0.1) est refusé ;
- **changer cette image pour les quatre tâches** ferait revoir et resigner les quatre. Une image séparée pour `prefetch-gomod` laisse
  `preparer-deb` et `preparer-rpm` intactes.

## 3. Ce que donnerait le nixpkgs déjà épinglé

Versions évaluées hors ligne, rien n'a été construit. « Refusé » : par les portes de la section 1, déduit.

| Binaire | nixpkgs épinglé | Face à closure |
|---|---|---|
| go | 1.26.4 au plus | admis, mais go refuserait oras (1.26.7) et chains (1.27.3) |
| node 22 | 22.22.2 | admis ; version du npm livré avec : N |
| python 3.13 | 3.13.12, pip 25.0.1 | **refusé** : pip 26 exigé |
| ruby 3.3 et 4.0 | rubygems 3.7.2 dans les deux cas | **refusé** : rubygems 4.0 exigé |
| maven | 3.9.11 | **refusé** : Maven 3.10 exigé. La disposition des dossiers l'est aussi : le script réel est dans `maven/bin`, pas dans `apache-maven-*/bin` (vu sur un Maven 3.10.2 du magasin de l'hôte) |
| java | 21 par défaut, 25 au plus | pas de porte ; seul Java 27 est mesuré |
| pnpm | 10.28.0 | pas de porte ; seul pnpm 12.26.0 est mesuré |
| cargo | 1.91.1 | pas de porte ; seul cargo 1.99.1 est mesuré |
| git | 2.51.2 (déjà dans l'image) | admis, à désigner par `CLOSURE_GIT` : `/usr/bin/git` n'existe pas dans l'image |

Le nixpkgs épinglé convient donc au service (gomod et npm), sous réserve du npm livré. Il ne convient pas à pip, bundler et Maven.

**Les archives amont ne se posent pas telles quelles non plus.** node, python, pnpm et cargo du banc sont liés à la glibc de
l'hôte (relevé par `ldd`), que l'image `scratch` ne fournit pas à l'emplacement attendu. L'archive amont de Go, elle, tourne
déjà dans l'image en service.

**Poids sur l'hôte** (ordre de grandeur, pas une taille d'image) : JDK 387 Mo, Go 253, node 205, Python 111, pnpm 65, cargo 35,
ruby et rubygems environ 30, Maven et greffon 31. Une image de tous les types dépasserait donc 1 Go avant compression.

## 4. Provenance actuelle des binaires du banc

- **Épinglés dans `mise.toml`** : node, python, Maven, pnpm ; Go et les deux yarn par des tâches `outils:*` avec contrôle
  d'empreinte ou de signature.
- **Hors de `mise.toml`** : Java 27 (linuxbrew), cargo 1.99.1 (rustup), ruby et rubygems (paquets Ubuntu), git (paquet Ubuntu),
  et le greffon Maven (premier téléchargement gelé par une liste d'empreintes, signatures `.asc` non vérifiées).

Ces derniers ont suffi pour mesurer. À part le greffon, le dépôt n'épingle ni leur version ni leur somme. Proposition : les y inscrire
avant de les mettre dans une image signée.

## 5. closure lui-même

- **Construction simple** : `go.mod` ne déclare aucune dépendance, et le binaire est compilé sans cgo. Sa construction n'a besoin
  d'aucun prefetch : pas de dépendance circulaire.
- **Reproductible sur l'hôte** : une recompilation du 22 décembre redonne le binaire du rejeu 41 (`e282a404…`).
- **Chaîne de compilation ancienne** : il est compilé par Go 1.24.7. go.dev ne propose plus que 1.27.5 et 1.26.12 (relevé du
  22 décembre) ; j'en déduis que la branche 1.24 n'est plus maintenue. Or closure fait lui-même du TLS et du HTTP avec la
  bibliothèque standard. Proposition : passer à une branche maintenue. Cela modifie le binaire et impose un rejeu complet.

## 6. Les trois décisions de Q7

**A. Étendue de l'image**
- **A1, le service seul** : closure, go, node 22 avec npm 10, git, python3 pour le contrôle du verrou npm, autorités, busybox.
  Image séparée, pour `prefetch-gomod` seulement. Un autre type entre quand un projet en service en a besoin.
- **A2, tous les types** : une grosse image, dont tout changement de version impose une nouvelle revue et une nouvelle signature.
- **A3, une image par type ou famille** : images plus petites, mais autant de tâches et de digests à revoir.

**B. Provenance des binaires**
- **B1, comme aujourd'hui** : nixpkgs épinglé pour node et git, archive amont vérifiée pour Go.
- **B2, archives amont épinglées** : versions mesurées au banc, mais il faut une base qui fournisse la glibc.
- **B3, base de distribution** : versions imposées par la distribution, face à des portes étroites (pip 26, rubygems 4.0, Maven 3.10).

**C. Qui construit closure et l'image**
- **C1, la voie actuelle** : `prefetch.sh` sur l'hôte, deux constructions comparées, puis signature. closure serait compilé par une
  chaîne Go maintenue, vérifiée par sum.golang.org.
- **C2, Nix** : dérivation pour closure et pour l'image, avec le Go 1.26.4 du nixpkgs épinglé, ou un nixpkgs plus récent. Prendre
  des sources par nixpkgs demande la parade `hashedMirrors = []` (constats M2 et DC1).
- **C3, une pipeline Tekton de la plateforme** : closure construit comme sample-app, avec la provenance de Chains. Elle va plus loin
  que l'image actuelle, qui n'en a pas. N.

## 7. Essai recommandé

**A1, B1 et C1, comme essai sur l'hôte.** Ce n'est pas encore une réponse à Q7. C'est la combinaison la plus proche de l'image en
service : seuls node et closure lui-même y sont nouveaux. closure n'a jamais tourné dans une telle image (aucune base, uid 65532,
`HOME=/tmp`, pas de `/usr/bin`). C3 reste possible ensuite, sans refaire A ni B.

**Ce que l'essai devrait montrer** (prédictions à commiter avant) :
1. le npm livré avec le node 22.22.2 du nixpkgs épinglé est un npm 10 ;
2. closure compilé par Go 1.27.3, déjà sur l'hôte, passe le rejeu complet ;
3. l'image est identique sur deux constructions ;
4. dans l'image, sans compte root, closure produit pour sample-app la même fermeture que sur l'hôte.

**Accord nécessaire** : télécharger node 22.22.2 et ses dépendances dans le magasin Nix de l'hôte (absent aujourd'hui). Rien d'autre à
installer. L'essai ne touche ni au cluster, ni à Zot, ni à la liste revue.

**Ce que l'essai ne remplace pas** : le pod d'essai exigé avant toute signature de tâche, et le choix du dernier correctif de Go au
moment de signer.

## 8. Points à ne pas perdre pour la revue de l'ADR 0009

- **pip, bundler, Maven, yarn, pnpm et cargo** resteraient mesurés au banc, sans image. À écrire dans l'ADR s'il passe à « Accepté ».
- **uv** : les roues passent par le vrai pip ; uv n'est pas lancé (écart au principe accepté le 22 décembre).
- **generic, rpm, deb** : pas de binaire d'origine lancé, closure télécharge.
- **Autorité privée** : la tâche en service monte l'autorité du PoC. go, npm, pnpm, yarn, cargo, pip et gem reçoivent
  `SSL_CERT_FILE` ; Maven ne le lit pas, il lui faudrait un magasin de certificats Java (N).
- **Versions figées par le projet** : une image ne peut pas prévoir toutes les versions de yarn 4 ni toutes les lignes `go` à venir.
  Un projet en avance sur l'image est refusé, pas servi par un téléchargement.
- **npm « sans Node dans l'image d'outils »** (ADR 0007, additif S4b) décrit Hermeto et ne vaut plus avec closure.

## 9. Additif du 2026-12-23T18:40:58Z : relevés avant de poser la question

Ce que Q7 décide : une **méthode**. Pod d'essai, liste revue, signature et mise en service restent des accords à part.

**Essai rejoué avec le binaire en vigueur** ([image-prefetch-c32c4143.txt](resultats/image-prefetch-c32c4143.txt), 18:36:44Z à 18:40:12Z, puis la façade) : `c32c4143…` recompilé à l'identique ; image
`sha256:8093a8a4…` identique sur deux constructions, 221 Mo ; IP-4 à IP-8 comme le matin ; IP-9 : 8 fichiers sur 9, le neuvième égal une fois son `abspath` neutralisé.
Toujours sur l'hôte, pour gomod et npm seulement.

**A1 a une échéance.** closure n'admet que node 22 et npm 10. Node 22 n'est plus maintenu après le 2027-04-30 (calendrier de nodejs/Release). Élargir la porte demandera un rejeu.

**B1 se garde comme méthode, pas avec l'épinglage actuel.**
- Le nixpkgs épinglé (25.11, arrêté le 30 juin) donne node 22.22.2. Cinq versions de sécurité de node 22 sont sorties depuis : 22.23.0, 22.23.2, 22.23.4, 22.23.5 et 22.24.0.
- `nixos-26.11` donne node 22.24.0 et git 2.56.1 ; `nixos-26.05` finit le 2026-12-31. Lu dans les branches, non construit ; le npm livré par nixpkgs n'est pas relevé (10.9.9 dans l'archive amont).
- `poc/benchmarks/nix/flake.lock` est aussi lu par `prefetch.sh`:55, qui construit l'image des quatre tâches signées. L'image de closure prendrait donc **son propre verrou**.
- Précédent : le propriétaire a retenu « (a) Figée » pour l'amorce rpm (ADR 0007, 19/11). Cette note dit elle-même qu'une exécution de code dans le pod de prefetch n'est pas couverte.
  Ici le pod a le réseau et lance npm : prendre des versions à jour à la première signature.

**C1 et C3 ont chacun un précédent.**
- **C1** : l'image de prefetch en service et l'image de build Go sont assemblées sur l'hôte, **sans provenance**. `prefetch.sh image` devrait échouer sur l'hôte actuel (ligne 87, déduit) :
  à corriger, ou à remplacer par le script de l'essai.
- **C3** : les images mock de la 05 sont construites par la plateforme, deux fois au même digest, avec une provenance signée par Chains (README de la brique 11, branche principale). Pour closure,
  ce n'est pas mesuré : il faudrait une pipeline et une fermeture des entrées Nix et Go.
- La brique 11 est close sans règle sur le lieu de construction des images d'outils.

**Deux Go distincts** : changer celui qui compile closure impose un rejeu complet ; changer celui que l'image embarque demande de refaire IP-4.

**Recommandation** : A1, B1 avec un verrou à jour et séparé, C1 pour commencer. C3 reste la suite possible, pour lever la dette de provenance, sans refaire A ni B.

## 10. Réponse du propriétaire à Q7 (relevée après la réponse, 2026-12-23T18:55:36Z)

**« Sur l'hôte (Reco.) »**, à « Que retenez-vous pour Q7 ? ». **Q7 est tranchée** ; ce que couvrait l'option :
- **A1** : l'image ne contient que ce qu'il faut pour gomod et npm. Un autre type entre quand un projet en service en a besoin.
- **B1** : node et git de Nix, avec un verrou **à jour et propre à cette image** ; Go amont vérifié par sum.golang.org.
- **C1** : construite sur l'hôte, deux constructions comparées. Prix accepté : pas de provenance signée. C3 (par la plateforme) reste possible ensuite.

C'est une méthode : rien n'est construit avec le nouveau verrou, ni signé, ni mis en service.

## 11. Additif du 2026-12-23T22:02:07Z : image construite avec son propre verrou

Fait sur « Préparer l'image (Reco.) » ([cadrage-image-prefetch.md](cadrage-image-prefetch.md), dernière partie). Verrou [banc/image-prefetch/flake.lock](banc/image-prefetch/flake.lock) sur `nixos-26.11` ; node 22.24.0,
npm 10.9.9, git 2.56.1, python 3.13.18, Go 1.27.5, closure `a1f65bbb…`. Image `sha256:92150d07…`, identique sur deux constructions ; mêmes fermetures que sur l'hôte et qu'à l'essai précédent.
- **Neuf** : l'image pose `CLOSURE_NPM_CLI`, car ce nixpkgs sépare npm de node.
- **Monter le verrou** : changer l'adresse dans `flake.nix`, refaire `flake.lock`, rejouer `banc/image_prefetch.sh closure entrees construire essais facade` (environ 6 minutes, sans rejeu complet : closure ne change pas).
- **Condition de signature, tranchée par le propriétaire** (« Trier les avis (Reco.) ») : chaque avis examiné avec une base du jour, openssl monté dès que le canal le permet. **Tri fait** le 2026-12-23T23:22:44Z : 168 avis, aucun KEV, 25 atteints ou non écartés plus un
  inconnu de Grype ; **validé par le propriétaire** (« Valider le tri (Reco.) », relevé 2026-12-23T23:35:00Z), la signature se demande à part : [cadrage-tri-avis.md](cadrage-tri-avis.md). **Tâche signée** le 2026-12-24T09:01:24Z, sur accord, hors service : [cadrage-signature-tache.md](cadrage-signature-tache.md). Ce qui suit est l'état d'avant.
- **Avant une signature** : attendre openssl 3.5.10 dans `nixos-26.11` (absente de la tête du canal ce jour ; condition à trancher de nouveau, deux failles demandent 3.5.11 : [relevé](cadrage-image-prefetch.md)), monter le verrou, puis avis de Grype à trier avec une base du jour.
