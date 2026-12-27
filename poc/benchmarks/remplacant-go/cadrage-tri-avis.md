# Tri des avis de l'image de prefetch de closure

Écrit le 2026-12-23T23:00:29Z, **avant le téléchargement de la base et tout scan**. Accord du propriétaire : « Trier les avis (Reco.) » : l'image peut être signée une fois chaque avis examiné avec une base
Grype du jour ; openssl est mis à jour dès que le canal le permet. L'accord couvre le téléchargement de la base et le tri sur l'hôte. **La signature sera demandée à part.**

- **Objet** : l'archive OCI publiée, `sha256:92150d07…`, digest contrôlé avant le scan. Ni cluster, ni Zot, ni VEX signé, ni changement de closure ou de l'image.
- **Banc** : [banc/tri_avis.sh](banc/tri_avis.sh). La base du jour (241 Mo, construite le 2026-12-23T06:20:21Z) va dans un dossier neuf ; celle du 30/11 n'est pas touchée.
- **Critère du projet** : la porte ne refuse qu'une faille exploitée connue (KEV) sans VEX valide (`poc/bricks/07a-sbom-grype/politique/porte/scan.rego`:135). Un avis « High » ne bloque pas par lui-même.
- **Le tri n'est pas un VEX** : l'ADR 0004 réserve `not_affected` au propriétaire, sur preuve, et note qu'aucun outil d'atteignabilité n'est évalué. Je sépare donc ce qui est prouvé de ce qui est jugé.

## Classes, fixées avant la mesure

| Classe | Sens | Preuve exigée |
|---|---|---|
| **A** | Corrigé par nixpkgs, Grype ne lit que la version | le correctif, lu dans son contenu et relié à l'avis |
| **B** | Code absent de l'image | binaire, symbole ou paquet absent, relevé dans l'image |
| **C** | Code présent, hors du chemin de closure pour gomod et npm : **jugé, non prouvé**, reste ouvert | le chemin nommé, et ce qui manque pour le prouver |
| **D** | Atteint, ou atteinte non écartée | rapporté au propriétaire |

Un avis sur la bibliothèque standard de Go 1.27.5 ou sur un module lié dans `closure` toucherait le binaire, donc un rejeu complet : il serait rapporté, pas corrigé ici.

## Prédictions

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| TA-1 | sha256 de la base égal à `latest.json` ; grype 0.104.1 la dit `valid` malgré le schéma v6.1.11 | un écart, un refus |
| TA-2 | Ancienne base sur l'archive : 62 avis, comme sur le dossier de construction | un autre compte |
| TA-3 | Base du jour : plus de 62 avis ; aucun KEV ; 2 critiques, les mêmes | un KEV, un critique neuf |
| TA-4 | openssl : 15 avis, les mêmes que la page d'OpenSSL ; témoins CVE-2026-120666 et CVE-2026-84785 présents. Confiance moyenne : les deux avis du 22/12 peuvent manquer | un autre compte |
| TA-5 | Aucun avis sur la bibliothèque standard de Go 1.27.5 ni sur un module lié dans `closure` | un avis |
| TA-6 | Tous les avis de modules Go viennent des `go.mod` des sources de Go, aucun d'un binaire | un avis tiré d'un binaire |
| TA-7 | libssh2 : les dix avis en classe A, un correctif lu pour chacun | un avis sans correctif |

## Verdicts (2026-12-23T23:09:55Z)

Journaux : [resultats/tri-avis-image.txt](resultats/tri-avis-image.txt). Table complète, une ligne par avis : [resultats/tri-avis-image.md](resultats/tri-avis-image.md).

| N° | Mesuré | Verdict |
|---|---|---|
| TA-1 | sha256 égal, base `valid` | **tenue** |
| TA-2 | 58 avis sur l'archive ; 62 sur son contenu déplié | **démentie** |
| TA-3 | 123 avis en réunissant les deux vues, 0 KEV ; 3 critiques, dont un neuf (`cross-spawn`, Windows) | **démentie sur les critiques** |
| TA-4 | openssl : 14 avis, témoins présents ; CVE-2026-120664 (22/12) manque | **démentie d'un avis** |
| TA-5 | Grype : aucun avis. Mais le code de GO-2026-5970 est bien dans Go 1.27.5 et dans `closure` | **démentie sur le fond** |
| TA-6 | tous dans des `go.mod` des sources de Go | **tenue** |
| TA-7 | dix correctifs lus, dans le paquet même de l'image | **tenue** |

**Angle mort trouvé (TA-2)** : selon qu'il lit l'archive ou un dossier, Grype ne voit pas les mêmes paquets. L'archive montre les paquets embarqués dans npm, le dossier montre les `go.mod` des sources de Go. Le relevé du 23/12
([image-prefetch-grype.txt](resultats/image-prefetch-grype.txt)) était fait sur un dossier : il **manquait tous les paquets de npm**. Le tri porte sur la réunion des deux.

**Classe E, ajoutée après la mesure** : « condition absente, relevée dans l'image » (autre système, fonction jamais nommée, module non chargé). Le code est là, donc ce n'est pas B ; l'absence est mesurée, donc ce n'est pas un simple
jugement (C). À confondre avec C si vous préférez la grille d'origine.

| Classe | Avis | Contenu |
|---|---|---|
| **A** corrigé | 23 | libssh2 (10), busybox (2), modules de Go (11) |
| **B** code absent | 19 | modules de Go non livrés (17), ada (homonyme), sqlite (programme absent) |
| **E** condition absente, relevée | 24 | tar (9), openssl (8), cross-spawn (3), picomatch (2), promzard, python |
| **C** jugé hors du chemin | 34 | npm (16), python (9), openssl (6), busybox, sqlite, `x/text` de Go |
| **D** atteint, ou non écarté | 23 | tar (14), brace-expansion (7), minimatch, semver |

À ces 123 s'ajoute **CVE-2026-120664** (openssl), que Grype ne connaît pas encore : **classe D**.

### Ce qui est atteint (classe D)

- **tar 7.5.22, dans npm (14)** : closure lance `npm ci`, qui déplie chaque archive du verrou. npm écarte tous les liens, ce qui rend sans effet les sept évasions par lien symbolique (essai avec témoin). Mais un **fichier** peut porter un
  `linkpath`, et le filtre le laisse passer. Mesuré : 4 000 segments prennent 2 s et 525 Mo, au-delà des 512 Mio du pod ; un `linkpath` ancêtre du fichier arrête l'extraction, et `npm ci` sort en code 1.
- **brace-expansion, minimatch, semver (9)** : motifs `workspaces` et plages de versions du projet. Dénis de service lus, non mesurés.
- **CVE-2026-120664** : node accepte toutes les erreurs pendant la vérification du certificat et tranche après (`crypto_tls.cc`:86). C'est la configuration visée. Un serveur TLS, ou quelqu'un sur le réseau, peut lui prendre jusqu'à une minute
  de calcul environ, selon OpenSSL ; la connexion est refusée ensuite. Lu, non mesuré.

**Effet : la demande échoue, elle ne produit pas une fermeture fausse.** Mesuré ensuite pour deux archives piégées (additif ci-dessous) ; lu dans le code pour les autres :
- l'attaquant doit être l'auteur du projet, celui d'une archive déjà épinglée par le verrou, ou le serveur ;
- six avis de tar faussent des noms de fichiers ou le découpage de l'archive, sans bloquer npm. Ils ne touchent que `node_modules`, que closure jette : elle ne garde que les archives du cache de npm, retrouvées par empreinte puis revérifiées
  face au verrou (`internal/closure/npm.go`, `digest.Verify`) ;
- un échec de npm, ou un délai de 1 800 s, fait refuser la demande.

### À savoir aussi

- **GO-2026-5970, classe C mais non corrigé** : Go 1.27.5, dernière version, embarque `x/text` 0.37.0, avec le défaut, et `closure` le lie par `net/http`. L'avis officiel n'a pas de plage « stdlib », donc aucun scan ne le signale.
  Le défaut est dans `norm.Iter`, et ni `net/http` ni les paquets `golang.org/x` livrés avec Go ne l'emploient (recherche dans les sources). Essai à l'appui : ces fonctions n'ont ni bloqué ni paniqué, alors que le témoin a bloqué 7 858 fois.
  La branche 1.27 de Go n'a pas la correction ; sa branche principale l'a.
- **Attendre npm n'aide pas** : npm 10.9.11, la dernière 10, garde tar 7.5.22, et les dernières npm 11 (11.21.3) et 12 (12.2.3) aussi. Aucune date de fin pour ces 14 avis ; closure n'admet que npm 10.
- **openssl 3.5.10 ne changerait rien aux avis de classe D** : CVE-2026-120664 demande la 3.5.11.

### Limites

- Les modules chargés sont relevés sur trois projets (sample-app, npm-chalk, npm-setup-node), 534 fichiers à chaque fois ; un autre projet pourrait en charger d'autres.
- La recherche de fonctions lit les noms dans les binaires ; un nom construit à l'exécution échapperait.
- Pour les 11 avis de Go en classe A, je me fie à la plage de l'avis officiel ; les correctifs n'ont pas été lus.
- Aucun VEX n'est écrit ni signé : l'ADR 0004 le réserve au propriétaire.

## Additif après relecture (2026-12-23T23:16:20Z), prédictions avant mesure

La relecture a relevé que l'effet des avis de classe D était seulement lu dans le code. L'archive piégée passe donc par le binaire en vigueur, avec un registre npm de banc en local
(`banc/tri-avis/piege.sh`). Chaque projet a deux dépendances : l'archive essayée et une archive saine.

| N° | Prédiction |
|---|---|
| **TA-8** | Témoin : code 0, les deux archives de la sortie égales à celles du registre |
| **TA-9** | `linkpath` ancêtre : closure sort en code non nul, sans `closure.json` |
| **TA-10** | 4 000 segments, sans limite de mémoire : code 0, archives égales. À 512 Mio, sans échange : code non nul, sans `closure.json` |

### Verdicts de l'additif (2026-12-23T23:22:33Z)

| N° | Mesuré | Verdict |
|---|---|---|
| **TA-8** | code 0, archives égales, avec et sans limite de mémoire | **tenue** |
| **TA-9** | code 2, trois refus, aucun fichier gardé ; mais `closure.json` **est** écrit, avec les refus | **démentie sur `closure.json`** |
| **TA-10** | sans limite : code 0, archives égales. À 512 Mio : npm meurt faute de mémoire, code 2, aucun fichier gardé ; `closure.json` écrit | **démentie sur `closure.json`** |

`closure.json` seul ne prouve donc pas une réussite : il faut lire le code de sortie ou la liste `refused`. La tâche d'essai s'arrête sur un code non nul (appel relu, `set -eu`).

### Avis masqués par les noms Nix

Nix nomme certains paquets autrement que la base des failles : `git-minimal`, `icu4c`, glibc en version `2.44-79`… Grype cherche alors un produit inconnu et **ne dit rien**, sans erreur. Les 53 paquets Nix de l'image ont été redemandés sous leur nom
officiel (table `banc/tri-avis/noms-nix.txt`, contrôlée complète par le script ; témoin git 2.50.0 : 13 avis).

**45 avis de plus, aucun KEV** : A 16, B 7, C 7, D 2, E 13.
- **git, node, curl** : aucun avis de plus, et la base connaît ces produits.
- **glibc (22)** : 13 corrigés, dont 12 par les correctifs que nixpkgs reprend de la branche 2.44 ; **2 en classe D** (additif suivant) ; les autres demandent un programme setuid, une locale ou un appel absents, ou sont jugés hors du chemin.
- **expat (6), non corrigés** : aucun XML n'est lu ici. git ne s'en sert que pour envoyer (`git-http-push`), jamais appelé.
- **ICU (1), non corrigé** : node n'appelle pas la fonction visée.

**Total : 168 avis (A 39, B 26, C 41, D 25, E 37), plus CVE-2026-120664 en classe D.** Table : [resultats/tri-avis-image.md](resultats/tri-avis-image.md).

**Limite** : pour 10 paquets, la base ne connaît aucun produit de ce nom : attr, gdbm, keyutils, libpsl, libunistring, mpdecimal, nghttp3, simdutf, uvwasi, zlib-ng. Leur « aucun avis » ne prouve rien.
Cette surdité touche **tout scan Grype d'une image faite avec Nix**, pas seulement celle-ci : une faille KEV sur git ou glibc y passerait sous silence.

### Additif (2026-12-23T23:26:28Z) : conversions d'encodage par git, prédiction avant mesure

Deux failles non corrigées de glibc (CVE-2026-121758, CVE-2026-124024) visent la conversion depuis ou vers un jeu choisi par l'attaquant. Ma raison ne regardait que npm, or la tâche lance git sur un dépôt écrit par l'auteur du projet.
**TA-11** : `git log` (en-tête `encoding` du commit) et `git checkout` (`working-tree-encoding`) ouvrent le module gconv demandé ; les deux avis passent en classe D. Témoin : même dépôt sans encodage, aucun module ouvert.

**Verdict (2026-12-23T23:28:44Z) : TA-11 tenue.** `git checkout` et `git log` ouvrent `ISO-2022-CN-EXT.so` ou `IBM1390.so` quand le dépôt les nomme ; aucun module pour le témoin. Les deux avis sont en **classe D**. Effet, lu dans les avis : git tombe,
et la tâche s'arrête (`set -eu`). Seule l'ouverture du module est mesurée, avec un texte ordinaire ; le plantage ne l'est pas. La tâche Hermeto en service clone aussi avec git : son image n'a pas été regardée.

### Ce que `publier-fermeture` devra faire

Après un refus, closure sort en code 2 mais écrit `closure.json` et `bom.json`, et **`bom.json` nomme les composants refusés**. L'appel de la tâche d'essai est nu (`closure fetch "$src" "$f" "$PAQUETS"`, sous `set -eu`) : elle s'arrête. `publier-fermeture` devra
en plus refuser une fermeture dont la liste `refused` n'est pas vide.

## Validation

**Tri validé par le propriétaire**, avec ses réserves : « Valider le tri (Reco.) » (relevé 2026-12-23T23:35:00Z). La condition de signature est remplie pour l'image `92150d07…` et la base du 23/12. La signature demande un accord à part *(donné et fait le 2026-12-24T09:01:24Z : [cadrage-signature-tache.md](cadrage-signature-tache.md))*. Quand openssl sera corrigé dans le canal :
reconstruire, republier, refaire l'essai, signer de nouveau.

## Le tri vaut-il pour l'image `6f9359b1…` ? (2026-12-27T14:35:15Z)

Contrôles faits après coup, sans prédiction écrite : ce sont des constats. [Journal](resultats/tri-avis-da50a7cc.txt).

- **Contenu** : cinq couches sur six sont celles de `92150d07…` ; seule change celle du binaire. `go version -m` est identique pour `a1f65bbb…` et `da50a7cc…` : Go 1.27.5, aucun module tiers.
- **Scan** : même base que le tri validé (23/12), vue archive : 94 avis des deux côtés, les mêmes, 0 KEV.
- **Seule partie qui dépend du code de closure**, l'archive npm piégée (TA-9, TA-10) : `npm.go` ayant changé, la sonde a été rejouée avec `da50a7cc…`. Mêmes codes et mêmes issues dans les cinq cas.

**Le tri du 23/12 se transpose donc à la nouvelle image.** Réserves inchangées : openssl 3.5.9, GO-2026-5970 non corrigé, et **aucun avis paru depuis la base du 23/12 n'a été cherché**. La vue « dossier » n'a pas été rejouée.
