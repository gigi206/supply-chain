# N-mutations : chaque refus de closure est-il tenu par un essai ?

Témoin prévu par le [cadrage](README.md) (section 6) et resté non joué dans l'[ADR 0009](../../../docs/adr/0009-remplacant-hermeto-go.md). Préparé le 2026-12-25 après « Continue » du propriétaire. À sec : ni VM, ni cluster, ni réseau. **Le code de closure n'est pas modifié**, seulement une copie.

## Méthode

- [`instrumenter.go`](banc/mutations/instrumenter.go) pose une garde numérotée devant chaque instruction qui fabrique une erreur. Une seule compilation sert à tous les essais ; une variable d'environnement choisit le refus neutralisé.
- [`mutations.py`](banc/mutations/mutations.py) reprend le périmètre de `mutations.py` de `fermer.py` : les essais unitaires, puis le corpus des lecteurs avec ses altérations.
- [`jouer.sh`](banc/mutations/jouer.sh) enferme le tout : seul le dossier de travail est inscriptible, aucun réseau, 12 Go de mémoire au plus.

**942 refus** sont comptés, avant toute mesure de survie. Hors champ :
- `return err`, qui transmet une erreur déjà faite ;
- les erreurs nommées au niveau du paquet (2) ;
- deux refus affectés par « := » (`before.go`:613, `network.go`:155).

**Ce que ce témoin ne dit pas** : les bancs de récupération de `rejeu_final.sh` ne sont pas joués avec les mutants (plus d'une heure par passage). Un survivant est un refus sans essai **dans ce périmètre**. Ce n'est ni un défaut de closure, ni un refus inutile.

## Prédictions (écrites avant la mesure)

- **MU-1** : le binaire compilé du dépôt est `a1f65bbb…`, celui en vigueur. Confiance haute.
- **MU-2** : sans mutant, les essais passent et les lecteurs rendent la même chose que ce binaire, sur tous les cas (14 231 attendus, plus ceux sans oracle). Un mutant inexistant ne change rien. Confiance haute. **Sinon, la mesure ne vaut rien.**
- **MU-3** : `go test` tue entre 35 et 60 % des refus. Confiance moyenne.
- **MU-4** : avec les lecteurs, au moins 70 % des refus d'`internal/lockfiles` sont tenus. Confiance moyenne.
- **MU-5** : les survivants se concentrent dans `internal/closure`, que seuls les bancs de récupération exercent. Confiance haute.
- **MU-6** : N-mutations **n'est pas tenu** au sens du cadrage (« chaque refus »), contrairement aux 177 sur 177 de `fermer.py`. Confiance haute.

**Premier lancement arrêté** (2026-12-25T22:55:56Z) : un essai d'`internal/closure` échouait sans aucun mutant. Cause : l'outil ne copiait pas `banc/`, que `maven_test.go` lit à côté du module. Outil corrigé, prédictions inchangées. Vu avant l'arrêt : MU-1 (`a1f65bbb…`) et le compte des refus atteints ; aucun verdict de mutant.

**Deuxième lancement arrêté** (2026-12-25T22:57:12Z à 22:59:52Z) : base verte, puis un mutant d'`internal/closure` a pris 12 Go, et le noyau a arrêté tout le groupe. Chaque processus est désormais borné à 4 Go (16 Go en tout) ; dépasser compte comme « tué ». Prédictions inchangées, mais **MU-3 paraît déjà fausse** : les essais Go n'atteignent que 276 refus sur 942.

**Troisième lancement arrêté** (2026-12-25T23:00:19Z à 23:14Z) : le témoin des lecteurs rendait 1 différence sur 600 avec un mutant inexistant. Cause : un refus de chemin cite un dossier voisin, qui porte le numéro de l'ouvrier du banc. closure n'est pas instable : 600 cas relus 12 fois avec le seul binaire du dépôt ne varient que par ce chemin. Comparaison corrigée. Vu avant l'arrêt : `go test` tue 237 refus sur 942 (25 %), donc **MU-3 est fausse**. Limites ramenées à 2 Go par processus et 6 Go en tout, pour laisser la mémoire à la brique 16.

**Quatrième lancement arrêté** (2026-12-25T23:17:37Z) : sans mutant, les essais d'`internal/xz` échouent sous 2 Go d'adresses. Retour à 4 Go par processus, 6 Go en tout.

## Verdicts (passage du 2026-12-25, 23:18:00Z à 23:33:37Z ; écrit le 2026-12-25T23:34:50Z)

Cinquième lancement, témoins verts : [journal](resultats/mutations-go.txt), un verdict par refus.

| Verdict | Refus | Part |
|---|---|---|
| Tenus par `go test` | 237 | 25,2 % |
| Tenus par les lecteurs seulement | 69 | 7,3 % |
| **Tenus** | **306** | **32,5 %** |
| Un autre refus prend le relais (seul le texte change) | 29 | 3,1 % |
| Atteints, sans effet visible | 40 | 4,2 % |
| Jamais atteints dans ce périmètre | 567 | 60,2 % |

- **MU-1 tenue** : binaire `a1f65bbb…`.
- **MU-2 tenue** : 15 146 cas égaux sur 15 146 ; 60 passages d'essais et 600 lectures avec un mutant inexistant, 0 différence.
- **MU-3 fausse** : 25 %, contre 35 à 60 % prédits. Les essais Go n'atteignent que 276 refus.
- **MU-4 fausse** : 83 refus sur 178 tenus dans `internal/lockfiles` (47 %), contre 70 % prédits.
- **MU-5 fausse** : la part de survivants d'`internal/closure` (68 %) est celle de l'ensemble (67,5 %). Les plus démunis sont `xz` (1 tenu sur 54), `debian` (1 sur 38), `rpm` (1 sur 13) et `gitrepo` (1 sur 15).
- **MU-6 tenue** : **N-mutations n'est pas tenu**. Les 177 sur 177 de `fermer.py` ne se comparent pas directement, voir plus bas.

### Ce qu'il faut en retenir

- **Aucun défaut de closure n'est montré.** Un survivant dit qu'aucun essai de ce périmètre ne verrait la disparition du refus, pas que le refus marche mal.
- **Le contrôle d'empreinte commun est tenu** (`digest.go`:130 et 140). Celui de Gradle ne l'est pas (`VerifyAmong`, lignes 167 et 173).
- **La redirection hors liste** (`network.go`:148) survit sans danger : c'est `CheckRedirect` qui bloque. Sans ce `return`, closure retente puis refuse (lu dans le code).
- **59 survivants sensibles sans aucune trace** : empreinte, signature, chemin, lien ou doublon, dont le texte n'apparaît dans aucun [journal de banc archivé](resultats/mutations-go-journaux.txt). 10 sont dans `xz.go`, 7 dans `digest.go`, 6 dans `sources.go`. Le tri se fait sur les mots du message : il peut en oublier. Un texte absent ne prouve pas que le refus n'a jamais servi, car plusieurs bancs n'archivent que leur bilan.

### Comparaison avec `fermer.py` (corrigée le 2026-12-25T23:37:36Z, après relecture)

J'avais écrit « dans le même périmètre » : c'est faux sur trois points, lus dans [`mutations.py`](../fermetures/mutations.py) et `lecteurs.py`.
- **Population** : 177 `raise` dans six fichiers (lecteurs et téléchargeur). Les 942 comptent aussi xz, sqlite, debian, rpm, la façade et les mandataires, sans équivalent là-bas.
- **Critère** : là-bas, un changement du texte d'un refus suffit à le dire tenu. Ici, ces 29 cas sont comptés à part.
- **Cas** : là-bas, le corpus sans altérations ; ici, 14 880 altérations en plus.

Le chiffre le plus proche est celui d'`internal/lockfiles` : 83 sur 178 (47 %), ou 99 (56 %) avec le critère de `fermer.py`. Et `fermer.py` partait de 33 refus tenus sur 119 à son [premier passage](../fermetures/resultats/mutations-1.log) : il est arrivé à 177 sur 177 par des essais ajoutés ensuite.

**Non fait** : les mutants n'ont pas été joués sur les bancs de récupération. Aucun essai n'a été ajouté.

## Essais des refus sensibles (prédictions écrites avant les essais, 2026-12-26T09:38:10Z)

Choix du propriétaire du 2026-12-26 : « Écrire les essais, sans rejeu complet ». Seuls des fichiers `_test.go` sont ajoutés. Cible : les 59 refus sensibles de [`mutations-go-journaux.txt`](resultats/mutations-go-journaux.txt). Les 40 refus « atteints sans effet » n'en font pas partie, sauf `xz.go`:306, qui est dans les deux listes.

**Règle d'écriture** : chaque essai exige le texte du refus visé, sur une entrée saine partout ailleurs. Sans ce refus, closure accepterait donc l'entrée. Quand un autre refus prend forcément le relais, l'essai ne tient que le texte : ces cas sont comptés à part.

| Attendu | Refus |
|---|---|
| **Inatteignables sans changer le code (4)**, lu | `cargo.go`:150 (le sha256 est comparé juste avant : il faudrait une collision) ; `hermeto/fetch.go`:329 et 336 (aucune variable posée deux fois avec deux valeurs, et `yarn` est exclu) ; `hermeto/fetch.go`:370 (rien ne crée de lien dans ce dossier) |
| **Tenus par le texte seul (7)** | `util.go`:57, `beyond_hermeto.go`:764 et 819, `python.go`:241 et 352, `after.go`:558, `maven.go`:618 |
| **Tenus, l'entrée serait acceptée ou closure planterait sans eux (48)** | les autres |

Deux refus ne s'atteignent que par un appel direct : `sources.go`:105 (les portes de yarn passent avant) et `yarn1.go`:504 (`Fetch` résout les liens avant).

- **RS-1** : 55 des 59 refus passent à « tenu par `go test` », 4 restent. Confiance moyenne.
- **RS-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **RS-3** : 942 sites, comme avant ; aucun refus tenu ne cesse de l'être ; le total passe de 306 à un nombre compris entre 361 et 375. Confiance moyenne.
- **RS-4** : aucun essai ne montre de défaut de closure. Confiance moyenne. Un défaut trouvé est consigné, pas corrigé.

### Verdicts des essais (passage du 2026-12-26, 10:06:25Z à 10:24:23Z ; écrit le 2026-12-26T10:25:34Z)

Onze fichiers `refusals_test.go`, aucun autre changement dans `fermeture/`. Témoins du banc verts, 0 KO : [journal](resultats/mutations-go-2.txt), [comparaison avec le 25/12](resultats/mutations-go-2-comparaison.txt).

| | 25/12 | 26/12 |
|---|---|---|
| Tenus par `go test` | 237 | 293 |
| Tenus par les lecteurs seulement | 69 | 69 |
| **Tenus, sur 942** | **306 (32,5 %)** | **362 (38,4 %)** |
| Refus sensibles visés, sur 59 | 0 | 55 |

- **RS-1 tenue** : 55 refus visés tenus ; les 4 restants sont ceux annoncés. Qu'ils soient inatteignables est lu dans le code, pas mesuré : dans `internal/environment`, une seule variable est posée deux fois (`PNPM_CONFIG_TRUST_LOCKFILE`), avec la même valeur ; aucune `YARN_*` hors de la famille `yarn` ; aucun lien n'est créé.
- **RS-2 tenue** : binaire recompilé `a1f65bbb…`.
- **RS-3 tenue** : les mêmes 942 sites, aucun refus perdu. Un refus gagné sans être visé : `network.go`:150.
- **RS-4 tenue** : aucun essai n'a montré de défaut de closure.

**Ce que ces essais tiennent vraiment** ([mesuré](resultats/mutations-go-2-sans-refus.txt) en neutralisant chaque refus) : sans lui, closure accepte l'entrée 46 fois et plante 2 fois (`control.go`:124, `proxy.go`:299). Les 7 autres fois, un autre refus arrête l'entrée : l'essai ne tient que la raison donnée. Deux des 46 acceptations ne valent que pour la fonction appelée seule : dans un vrai lancement, une porte passe avant `sources.go`:105, et `Fetch` résout les liens avant `yarn1.go`:504. Le compte est celui prédit, la liste non : `maven.go`:618 protège vraiment, et `sources.go`:174 ne tient que par le texte (un digest absent est refusé juste après).

**N-mutations reste non tenu** : 580 refus sur 942 ne sont pas tenus dans ce périmètre (515 jamais atteints, 39 atteints sans effet, 26 relayés). Aucun n'est plus « sensible et sans trace », sauf les 4 inatteignables ; ce tri se fait sur les mots du message et peut en oublier.

**Non fait** : le rejeu complet (choix du propriétaire), les mutants sur les bancs de récupération, les 39 refus atteints sans effet. Après le passage, un seul commentaire d'essai a été corrigé (`sources.go`:174, « text only ») : il décale d'une ligne les renvois 230 et suivants vers les essais d'`internal/closure`. `mutations-go-journaux.txt` reste la liste du 25/12, que lisent `comparer.py` et `sans_refus.sh` : ne pas la régénérer.

## Les 39 refus « atteints sans effet » (tri et prédictions écrits avant les essais, 2026-12-26T10:55:34Z)

Après « Continue » du propriétaire. Son choix du 26/12 (« sans rejeu complet ») portait sur les 59 refus sensibles : il est **étendu ici par la session** à ces 39, avec la même limite, seulement des fichiers `_test.go`. Liste : [`mutations-go-atteints.txt`](resultats/mutations-go-atteints.txt).

**Règle** : un essai n'est écrit que si le refus change autre chose que le texte. Un refus dont un autre prend le relais, sans autre conséquence, est consigné et reste non tenu : un essai sur son seul message ferait monter le chiffre sans rien protéger. Le passage précédent avait compté 7 essais de ce genre ; ils restent, et restent dits.

| Sans le refus (lu dans le code) | Refus |
|---|---|
| **L'entrée fautive serait acceptée (17)** | `maven.go`:90, 324, 353, 370 ; `pip.go`:90 ; `yarn.go`:473, 535 ; `yarn1.go`:195 ; `util.go`:74 ; `control.go`:74 ; `version.go`:173 ; `digest.go`:100 ; `jsonstrict.go`:89 ; `input.go`:140 ; `proxy.go`:252 ; `settings.go`:89 ; `lzma2.go`:465 |
| **Le compte rendu perdrait un refus (5)** | `fetch.go`:425 (SBOM) ; `maven.go`:507, 517, 560 ; `yarn1.go`:329 |
| **Un autre refus, mais une autre conséquence (4)** | `maven.go`:231 (tout le prefetch s'arrête, au lieu du seul paquet) ; `yarn.go`:167 (« non pris en charge » au lieu de « rejeté ») ; `yarn.go`:519 (l'archive est téléchargée avant le refus) ; `network.go`:148 (trois tentatives au lieu d'une) |
| **Le texte seul change, pas d'essai (10)** | `cargo.go`:39, 140, 204 ; `closure.go`:235 ; `npm.go`:316 ; `yarn.go`:305, 492 ; `input.go`:224 ; `others.go`:921 ; `proxy.go`:264 |
| **Rien ne change, aucun essai possible (3)** | `util.go`:106, `yamlstrict.go`:388, `python.go`:392 : la suite du code rend le même refus, au mot près |

- **AE-1** : les 26 premiers passent à « tenu par `go test` », les 13 autres restent en « atteint sans effet ». Confiance moyenne.
- **AE-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **AE-3** : 942 sites, aucun refus perdu, total entre 388 et 392. **N-mutations restera non tenu.** Confiance moyenne.
- **AE-4** : aucun essai ne montre de défaut de closure. Confiance moyenne. Un défaut trouvé est consigné, pas corrigé.

**Premier lancement arrêté** (2026-12-26T10:57:32Z à 11:11:35Z) : le groupe a atteint ses 6 Go et le noyau a tué le script du banc au lieu du mutant, de même priorité. Aucun journal écrit. Au passage de 10:06Z, le noyau avait déjà tué 13 mutants ainsi. Banc corrigé le 2026-12-26T11:12:03Z : les mutants sont désormais tués les premiers ; leur mort compte comme « tenu », ce qui était déjà le cas. Prédictions inchangées. Vu avant l'arrêt : témoins verts, binaire `a1f65bbb…`, 318 refus tenus par `go test` (25 de plus que le matin, pour 26 visés).

**Défaut mineur trouvé avant le banc, donc AE-4 fausse** : `util.go`:74 ne regarde que la longueur, et le décodeur de Go saute les retours à la ligne. Un `contentHash` NuGet qui en contient quatre est lu, alors que Python (`validate=True`) le refuse. Mesuré à part. L'empreinte lue est la même et reste vérifiée : aucun fichier n'entre à tort. Non corrigé : tout changement du code impose le rejeu complet.

### Verdicts des 39 (passage du 2026-12-26, 11:12:07Z à 11:26:24Z ; écrit le 2026-12-26T11:27:10Z)

Neuf fichiers `refusals_test.go`, aucun autre changement dans `fermeture/`. Témoins verts, 0 KO : [journal](resultats/mutations-go-3.txt), [comparaison avec 10:06Z](resultats/mutations-go-3-comparaison.txt), [closure sans chaque refus](resultats/mutations-go-3-sans-refus.txt). Le noyau a tué 9 mutants au plafond de mémoire, jamais le script.

**387 refus sur 942 sont tenus (41,1 %)**, contre 362 : 318 par `go test`, 69 par les lecteurs seuls. **N-mutations reste non tenu** : 555 ne le sont pas (515 jamais atteints, 26 relayés, 14 atteints sans effet).

- **AE-1 fausse d'un refus** : 25 sur 26. `jsonstrict.go`:89 était mal lu : une liste coupée est refusée juste après par « extra data ». Il rejoint ceux dont seul le texte change (11 au lieu de 10). Son essai reste, avec un commentaire corrigé après le passage : il tient qu'une liste coupée est refusée, pas par lequel des deux.
- **AE-2 tenue** : binaire recompilé `a1f65bbb…`.
- **AE-3 fausse d'une unité** : 387, pour 388 à 392 prédits. Mêmes 942 sites, aucun refus perdu.
- **AE-4 fausse** : le défaut mineur du `contentHash` NuGet, plus haut.

**Mesuré en neutralisant chacun des 25** : closure accepte l'entrée fautive 16 fois ; un refus disparaît du compte rendu 5 fois, dont une dans le SBOM seul ; un autre refus prend le relais avec une autre conséquence 4 fois. Ces 16 acceptations sont celles de la fonction essayée seule. Dans un vrai lancement, un contrôle suivant peut encore arrêter l'entrée : par exemple, `pipRun` compare le nom du fichier écrit par pip.

**Restent 14 refus atteints sans effet**, sans essai par choix : 11 dont seul le texte change, 3 doublés par le même refus au mot près.

**Non fait** : rejeu complet, mutants sur les bancs de récupération, correction du défaut du `contentHash`.

**Précisions après relecture (2026-12-26T11:30:13Z)**

- **Les quatre « autre conséquence »** : ce que le journal montre, c'est l'autre refus. La conséquence est mesurée pour `yarn.go`:519 seulement (une requête part sans le refus) : son essai regardait le texte d'abord, il regarde maintenant la requête d'abord, et cette ligne a été rejouée seule. Pour `network.go`:148, l'essai contrôle aussi le nombre de requêtes, mais la plainte gardée est celle du texte. Pour `maven.go`:231 (arrêt de tout le prefetch) et `yarn.go`:167 (code 8 au lieu de 5), l'essai tient la nature de l'erreur ; la suite est lue dans le code.
- **Défaut du `contentHash` confirmé face à l'oracle** : le lecteur `nuget` de `fermetures/verrous/au_dela.py`, exécuté sur les mêmes verrous, refuse quatre retours à la ligne en fin d'empreinte, ou `\r\n\r\n` au milieu ; closure les lit. Les deux refusent un seul retour à la ligne.
- **Le banc a changé entre les deux passages comparés** (priorité donnée aux mutants quand la mémoire manque). Les seuls changements de verdict sont les 25 passages de « sans effet » à « tenu par `go test` ».

## 83 refus « jamais atteints » de cinq paquets (tri et prédictions écrits avant les essais, 2026-12-26T12:33:04Z)

Après « Continue » du propriétaire. Sur les 515 refus jamais atteints, la session prend une tranche : `internal/debian` (33), `internal/rpm` (12), `internal/gitrepo` (14), `internal/digest` (7) et `internal/environment` (17). Ce sont des fonctions essayables seules, qui lisent des fichiers reçus ou préparent la construction. Le choix « sans rejeu complet » du propriétaire est **étendu une nouvelle fois par la session**, avec la même limite : seulement des fichiers `_test.go`. Liste : [`mutations-go-analyseurs.txt`](resultats/mutations-go-analyseurs.txt).

**Laissés de côté** : 432 refus, dont 200 dans `internal/closure`, qui demandent surtout les vrais outils ou un registre, et `xz` (41), `sqlite` (22), les lecteurs de formats. N-mutations ne peut donc pas être tenu par cette tranche.

**Même règle** : un essai seulement si le refus change autre chose que le texte.

| Sans le refus (lu dans le code) | Refus |
|---|---|
| **L'entrée fautive serait acceptée, ou closure planterait (76)** | tous les autres |
| **Le texte seul change, pas d'essai (7)** | `deb.go`:99 ; `version.go`:22, 170 ; `debrpm.go`:39, 43 ; `inject.go`:98 ; `managers.go`:99 |

- **AN-1** : 76 refus passent à « tenu par `go test` », les 7 autres non. Confiance moyenne.
- **AN-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **AN-3** : 942 sites, aucun refus perdu, total entre 460 et 466. **N-mutations restera non tenu.** Confiance moyenne.
- **AN-4** : les essais ne montrent pas d'autre défaut que les deux ci-dessous. Confiance moyenne.

**Deux défauts mineurs trouvés à la lecture, mesurés par une sonde jetable avant ce tri, non corrigés** (tout changement du code impose le rejeu complet) :
- **closure plante sur un rpm fabriqué** (`rpm/header.go`:245) : un index de dossier écrit sur 64 bits et supérieur à 2^63 passe le contrôle de borne, puis l'accès au tableau panique. Attendu : le refus « file list inconsistent ». Rien n'est admis : closure s'arrête.
- **La taille d'une ligne de `Release` est lue trop largement** (`debian/control.go`:159) : `12abc` vaut 12, `0x10` vaut 16, `010` vaut 8. L'empreinte sha256 de l'index reste vérifiée, ainsi que la taille lue : aucun index altéré n'entre.

### Verdicts des 83 (passage du 2026-12-26, fin à 12:50:03Z ; écrit le 2026-12-26T12:50:54Z)

Cinq fichiers `refusals_test.go`, dont trois nouveaux ; aucun autre changement dans `fermeture/`. Témoins verts, 0 KO : [journal](resultats/mutations-go-4.txt), [comparaison avec 11:12Z](resultats/mutations-go-4-comparaison.txt), [closure sans chaque refus](resultats/mutations-go-4-sans-refus.txt).

**462 refus sur 942 sont tenus (49,0 %)**, contre 387 : 393 par `go test`, 69 par les lecteurs seuls. **N-mutations reste non tenu** : 480 ne le sont pas (440 jamais atteints, 26 relayés, 14 atteints sans effet). Dans `digest`, `gitrepo` et `rpm`, tous les refus sont tenus.

- **AN-1 fausse d'un refus** : 75 sur 76. `environment.go`:53 était mal classé : sans lui, un chemin vide est refusé juste après. Vu en écrivant les essais, avant le banc.
- **AN-2 tenue** : binaire recompilé `a1f65bbb…`.
- **AN-3 tenue** : mêmes 942 sites, aucun refus perdu, 462 pour 460 à 466 prédits.
- **AN-4 tenue** : les essais n'ont pas montré d'autre défaut. Les deux défauts ci-dessus viennent de la lecture, pas des essais.

**Mesuré en neutralisant chacun des 75** : la fonction accepte l'entrée fautive 48 fois, et plante 26 fois. Une fois, un autre refus prend le relais et seul le texte change : `rich.go`:110, que le tri avait mal lu. Il est compté comme tenu, sans rien protéger de plus. Ces mesures valent pour la fonction seule : dans un vrai lancement, un contrôle voisin peut encore arrêter l'entrée.

**Changé après le passage** : l'essai de `gitrepo.go`:110 ne tenait que le texte. Un cas a été ajouté (un arbre sans espace ni octet nul), et cette ligne a été rejouée seule : sans le refus, closure plante. Elle est comptée dans les 26.

**Restent 8 refus sans essai** dans cette tranche, par choix : sans eux, un autre refus arrête l'entrée. Pour `managers.go`:99, un fichier incomplet resterait en plus dans le dossier de travail avant ce refus (lu).

**Non fait** : rejeu complet, mutants sur les bancs de récupération, correction des trois défauts mineurs (`contentHash`, rpm fabriqué, taille de `Release`), les 440 refus jamais atteints.

## 100 refus « jamais atteints » des lecteurs de formats (tri et prédictions écrits avant les essais, 2026-12-26T13:05:52Z)

Après « Continue » du propriétaire. Tranche : `internal/xz` (41), `internal/sqlite` (22), `internal/format/*` (30), `internal/common` (6) et `internal/sbom` (1). Même extension par la session du choix « sans rejeu complet », même limite : seulement des fichiers `_test.go`. Liste : [`mutations-go-formats.txt`](resultats/mutations-go-formats.txt). La tranche suivante serait `internal/lockfiles` (70).

**Même règle** : un essai seulement si le refus change autre chose que le texte. « Sans le refus » s'entend comme le banc le fait : un refus en fin de fonction rend alors une valeur vide.

| Sans le refus (lu dans le code) | Refus |
|---|---|
| **L'entrée fautive serait acceptée, ou closure planterait (72)** | tous les autres |
| **Un autre refus, mais une autre conséquence (1)** | `xz.go`:376 (le contenu de trop sort du lecteur avant le refus) |
| **Le texte seul change, pas d'essai (20)** | `lzma2.go`:47, 66, 249, 267, 279, 299, 328, 417, 421 ; `xz.go`:75, 158, 175, 317 ; `sqlite.go`:188, 218 ; `tomlstrict.go`:517, 580 ; `util.go`:90, 247, 281 |
| **Inatteignables, pas d'essai (7)** | `lzma2.go`:378, 431 (une distance déjà contrôlée ne peut plus sortir du dictionnaire) ; `sqlite.go`:210 (l'en-tête tient toujours dans 480 octets) ; `jsonstrict.go`:65, 93, 100 (le lecteur de Go refuse avant) ; `sbom/model.go`:298 (un composant refusé prend une autre référence) |

- **LF-1** : 73 refus passent à « tenu par `go test` », les 27 autres non. Confiance moyenne.
- **LF-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **LF-3** : 942 sites, aucun refus perdu, total entre 531 et 537. **N-mutations restera non tenu.** Confiance moyenne.
- **LF-4** : les essais ne montrent pas d'autre défaut que les trois ci-dessous. Confiance moyenne.

**Trois défauts mineurs trouvés à la lecture, mesurés par une sonde jetable avant ce tri, non corrigés** (tout changement du code impose le rejeu complet). Témoin pour `xz` : la commande xz 5.8.5 sur les mêmes octets.
- **closure plante sur une base SQLite fabriquée** (`sqlite.go`:324) : une valeur annoncée à près de 2^63 octets fait déborder le contrôle de borne. Mesuré par `Keys`, pour un texte et pour un blob. Attendu : « record value leaves the record ». Seul fichier lu ainsi : l'`index.db` que pnpm vient d'écrire. closure s'arrête, rien n'est admis.
- **Le décodeur `xz` accepte une suite que le vrai xz refuse** (`lzma2.go`:287) : un bloc compressé, un bloc brut qui remet le dictionnaire à zéro (octet `01`), puis un bloc compressé sans nouvelles propriétés. xz répond « Compressed data is corrupt ». Les empreintes ne dépendent pas de ce décodeur.
- **Le décodeur `xz` refuse à tort un flux correct de plus de 4 Gio** (`lzma2.go`:420) : le compteur de position tient sur 32 bits et repasse par zéro. Une répétition placée exactement à 4 Gio du dernier effacement du dictionnaire est refusée ; xz la lit. Mesuré avec 65 536 blocs de 64 Kio, et le témoin d'un bloc de moins passe.

**Plus strict que xz, sans être un défaut d'admission** : `lzma2.go`:340 refuse aussi un bloc compressé sans remise à zéro après un bloc brut `02`, que xz lit. L'essai prend donc le cas `01`, refusé par les deux.

**Lecteur JSON face à Python** (400 000 textes courts engendrés) : aucun n'atteint les lignes 65, 93 et 100. Le lecteur compilé par Go 1.27.5 est `v2_stream.go`.

### Verdicts des 100 (passage du 2026-12-26, 13:09:00Z à 13:27:10Z ; écrit le 2026-12-26T13:27:41Z)

Sept fichiers `refusals_test.go`, dont deux nouveaux ; aucun autre changement dans `fermeture/`. Témoins verts, 0 KO : [journal](resultats/mutations-go-5.txt), [comparaison avec le passage précédent](resultats/mutations-go-5-comparaison.txt), [closure sans chaque refus](resultats/mutations-go-5-sans-refus.txt).

**535 refus sur 942 sont tenus (56,8 %)**, contre 462 : 466 par `go test`, 69 par les lecteurs seuls. **N-mutations reste non tenu** : 407 ne le sont pas (367 jamais atteints, 26 relayés, 14 atteints sans effet).

- **LF-1 tenue** : 73 refus tenus, les 27 autres non, un à un comme annoncé.
- **LF-2 tenue** : binaire recompilé `a1f65bbb…`.
- **LF-3 tenue** : mêmes 942 sites, aucun refus perdu, 535 pour 531 à 537 prédits.
- **LF-4 fausse d'un défaut** (corrigé après relecture, 2026-12-26T13:31:09Z) : la confrontation des bases d'essai à SQLite en montre un quatrième, plus bas.

**Mesuré en neutralisant chacun des 73** : la fonction accepte l'entrée fautive 59 fois et plante 13 fois ; une fois (`xz.go`:376), un autre refus arrête le flux, mais deux octets de trop sont déjà sortis. Ces mesures valent pour la fonction seule.

**Entrées fabriquées confrontées aux vrais outils, avant le banc, dans une copie jetable** (rien d'archivé que ce compte) :
- `xz` : 58 flux, mêmes verdicts que xz 5.8.5. Le type de contrôle 2 est à part : l'essai omet ses quatre octets, et les deux refusent. Avec eux, xz décode en avertissant qu'il ne vérifie rien (code 2) ; closure refuse exprès.
- TOML : 23 textes, mêmes verdicts et mêmes messages que `tomllib`.
- YAML : 15 textes, mêmes verdicts que l'oracle, messages traduits.
- SQLite 3.50.4 : 26 bases lues par un `select` (j'avais d'abord écrit « un seul verdict différent », à tort : je jugeais sur `integrity_check`, qui se plaint de toutes ces bases).
  - 18 fois, même verdict.
  - 7 fois, closure est plus stricte : SQLite rend une valeur vide, un nombre ou la ligne, là où closure refuse (varint, taille, cellule ou pointeur hors de la page, type de colonne 10, première colonne qui n'est pas un texte, boucle de débordement).
  - 1 fois, closure est plus large : **défaut mineur, non corrigé** (`sqlite.go`:272 et 217). Elle lit un arbre jusqu'à 64 niveaux et une page intérieure sans cellule. SQLite refuse toute page intérieure sans cellule, et un arbre de 20 pages intérieures ou plus au-dessus de la feuille (mesuré : 19 passent, 20 non). Compté comme défaut, comme la suite de blocs `xz` : closure lit ce que l'outil d'origine refuse. Seul fichier concerné : l'`index.db` écrit par pnpm, dont les clés sont ensuite comparées à celles attendues.
- JSON : 400 000 textes, 74 écarts avec Python, tous sur `NaN` ou `Infinity`, que Python lit et que closure refuse (ce n'est pas du JSON). closure n'en lit aucun que Python refuse.
- XML : Python refuse aussi les documents sans élément ou à deux racines ; il lit un `DOCTYPE`, que closure refuse exprès.

**Restent 27 refus sans essai** dans cette tranche : 20 dont seul le texte change, 7 inatteignables (lu ; pour les trois de JSON, aucun des 400 000 textes engendrés ne les atteint).

**Non fait** : rejeu complet, mutants sur les bancs de récupération, correction des sept défauts mineurs (`contentHash`, rpm fabriqué, taille de `Release`, base SQLite qui fait planter, arbre SQLite trop profond ou vide, suite de blocs `xz`, flux `xz` de plus de 4 Gio), les 367 refus jamais atteints.

## 70 refus « jamais atteints » des lecteurs de verrous (tri et prédictions écrits avant les essais, 2026-12-26T14:18:42Z)

Après « Continue » du propriétaire. Tranche : tous les refus jamais atteints d'`internal/lockfiles`. Même extension par la session du choix « sans rejeu complet », même limite : seulement des fichiers `_test.go`. Liste : [`mutations-go-verrous.txt`](resultats/mutations-go-verrous.txt).

**Même règle** : un essai seulement si le refus change autre chose que le texte. Ici, une valeur d'un mauvais type devient souvent un texte vide, qu'un contrôle suivant refuse : ces refus-là restent sans essai.

| Sans le refus (lu dans le code) | Refus |
|---|---|
| **L'entrée fautive serait acceptée (49)** | tous les autres |
| **closure planterait (7)** | `beyond_hermeto.go`:407, 752 ; `others.go`:403 (rien avant la flèche ; avec trois mots, la ligne serait acceptée) ; `pnpm.go`:33 (clé vide seulement : les autres clés sont refusées juste après) ; `python.go`:147, 218 (inclusion sans fin), 449 |
| **Le texte seul change, pas d'essai (11)** | `beyond_hermeto.go`:96, 627, 734 ; `npm.go`:24 ; `packages.go`:33 ; `pnpm.go`:139, 243 ; `python.go`:155, 175, 287, 385 |
| **Doublés au mot près, pas d'essai (2)** | `beyond_hermeto.go`:851 (le lecteur XML refuse avec le même texte ; seul un commentaire qui cite `<!DOCTYPE` serait lu, sans danger) ; `yarn.go`:495 |
| **Inatteignable, pas d'essai (1)** | `yarn.go`:140 (un descripteur entre guillemets se lit toujours comme une chaîne) |

- **LV-1** : 56 refus passent à « tenu par `go test` », les 14 autres non. Confiance moyenne.
- **LV-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **LV-3** : 942 sites, aucun refus perdu, total entre 588 et 593. **N-mutations restera non tenu.** Confiance moyenne.
- **LV-4** : les essais ne montrent pas d'autre défaut que les trois ci-dessous. Confiance moyenne.

**Sonde jetable jouée avant ce tri** : chaque valeur de vrais verrous est remplacée par une valeur d'un autre type, ou ôtée, puis lue par closure et par l'oracle. 30 144 verrous, onze types (npm, yarn 2+, pnpm, cargo, uv, poetry, pipfile, composer, conan, nuget, generic), plus 70 verrous maven écrits à la main. closure ne plante jamais. Les longs verrous de composer, poetry, pipfile, conan, nuget et generic ont été raccourcis. Sans oracle, donc non confrontés : `deb.go`, la liste des paquets (`packages.go`), `PnpmInfo`, `GenericNames` et les verrous rpm.

**Trois défauts mineurs trouvés ainsi, non corrigés** (tout changement du code impose le rejeu complet). Aucun verrou des corpus n'a cette forme ; qu'aucun vrai outil ne l'écrive n'est pas mesuré. Dans les trois cas, l'oracle s'arrête et closure continue.
- **maven** (`others.go`:836) : `dependencies`, `mavenPlugins`, `mavenExtensions` ou `boms` de premier niveau qui n'est pas une liste est ignoré sans un mot. La fermeture serait incomplète ; rien n'entre à tort. Plus bas dans l'arbre, la même faute est refusée (`others.go`:808).
- **NuGet** (`beyond_hermeto.go`:925) : même chose pour `dependencies` qui n'est pas un dictionnaire.
- **Un champ secondaire d'un mauvais type est lu comme absent ou vide** : `contentHash` NuGet (empreinte vide, que le téléchargement refuse, lu dans `digest.go`:129), `hashes` d'un `Pipfile.lock` (« aucune empreinte », refusé sans complément relu, lu dans `closure.go`:233), `classifier` maven d'un verrou generic (un autre fichier serait demandé, son empreinte reste vérifiée), `wheels` vide de uv, `groups` de poetry et `dependencies` de yarn 2+ (étiquette « dev » et arêtes du SBOM).

**Plus strict que l'oracle** : un nom cargo qui n'est pas un texte, un `sdist` de uv, un artefact maven de generic ou une entrée pipfile mal formés.

### Verdicts des 70 (passage du 2026-12-26, 14:20:57Z à 14:38:15Z ; écrit le 2026-12-26T14:42:31Z)

Un seul fichier d'essais change (`internal/lockfiles/refusals_test.go`), rien d'autre dans `fermeture/`. Témoins verts, 0 KO : [journal](resultats/mutations-go-6.txt), [comparaison avec le passage précédent](resultats/mutations-go-6-comparaison.txt), [closure sans chaque refus](resultats/mutations-go-6-sans-refus.txt). Un calcul étranger au projet occupait environ huit cœurs sur seize au lancement ; les témoins du banc, joués sous la même charge, n'ont aucun échec.

**591 refus sur 942 sont tenus (62,7 %)**, contre 535 : 522 par `go test`, 69 par les lecteurs seuls. **N-mutations reste non tenu** : 351 ne le sont pas (311 jamais atteints, 26 relayés, 14 atteints sans effet).

- **LV-1 tenue** : 56 refus tenus, les 14 autres non, un à un comme annoncé.
- **LV-2 tenue** : binaire recompilé `a1f65bbb…`.
- **LV-3 tenue** : mêmes 942 sites, aucun refus perdu, 591 pour 588 à 593 prédits.
- **LV-4 tenue** : ni les essais ni leur confrontation à l'oracle ne montrent un quatrième défaut dans cette tranche.

**Mesuré en neutralisant chacun des 56** : la fonction accepte l'entrée fautive 49 fois et plante 7 fois. La ligne de `python.go`:218 est vide dans le relevé, car le script coupe à 100 s ; rejouée seule, closure s'arrête en débordement de pile après 1 min 58. Ces mesures valent pour la fonction seule : dans un vrai lancement, un contrôle suivant peut encore arrêter l'entrée.

**Essais confrontés à l'oracle, avant le banc, dans une copie jetable** (rien d'archivé que ce compte) : sur les 51 projets essayés par les lecteurs, 40 ont un lecteur dans l'oracle, 11 sont des verrous deb, qu'il ne lit pas.
- Les 40 projets sains : tous lus par l'oracle.
- Les 40 versions fautives : 39 refusées (26 refus, 13 arrêts sur une exception). La dernière, `workspaces` en simple texte, est lue par l'oracle et refusée par closure : plus stricte.
- Les 4 `go.mod` fautifs : refusés aussi par le vrai `go` 1.27.5 (trois à la lecture, le remplacement sans `go.mod` par `go list -m all`).

**Restent 14 refus sans essai** dans cette tranche : 11 dont seul le texte change, 2 doublés au mot près, 1 inatteignable (lu).

**Non fait** : rejeu complet, mutants sur les bancs de récupération, correction des dix défauts mineurs (les sept d'avant, plus les trois ci-dessus), les 311 refus jamais atteints, dont 200 dans `internal/closure` et 45 dans `internal/hermeto`.

**Précisions après relecture (2026-12-26T14:45:21Z)**

- **La sonde avait aussi montré des entrées différentes, que je n'avais pas lues.** Douze verrous refaits à la main, lus par closure et par l'oracle, puis menés jusqu'à `closure fetch` sans réseau : aucun plantage, le compte reste à dix.
  - uv (`url` d'un `sdist` ou d'un `wheel`, `source` en `url`, `path`, `editable` ou `virtual`) et composer (`source.url`) : l'oracle garde la valeur du mauvais type, closure la met à vide. C'est la même faute que le troisième défaut ci-dessus, qui s'étend donc à ces champs.
  - Ensuite, closure refuse `source.url`, `source.path` et `composer` faute d'adresse. Pour un `sdist` ou un `wheel`, elle interroge l'index du registre, puis s'arrête faute de réseau ; la vérification de l'empreinte qui suivrait est lue, pas mesurée. Avec `editable` ou `virtual`, le lancement réussit : le composant local est inscrit au SBOM sans chemin, et aucun fichier n'entre.
  - generic : `type` en liste, remplacé par `jar` chez closure ; un `classifier` correct donne un qualificatif de PURL que l'oracle n'écrit pas, écart voulu ([cadrage-generic.md](cadrage-generic.md), « Classifier (C3) »).
- **Dix-huit des 56 refus tenus n'ont pas d'oracle** : 9 pour deb, 9 dans `ReadPackages`, `GenericNames`, `PnpmInfo` et l'option des espaces de travail. Leurs essais ne tiennent que ce que closure doit refuser selon son propre code.
- **La sonde n'a pas couvert** yarn 1, gomod, bundler, pip, gradle, cmake, meson ni les sous-modules git.
- **Corrigé après le commit des prédictions** (dans celui des essais, sans le dire alors) : 70 verrous maven dans la sonde, pas 66. Aucune prédiction n'en dépend.

## 45 refus « jamais atteints » de la façade Hermeto (tri et prédictions écrits avant les essais, 2026-12-26T15:17:55Z)

Après « Continue » du propriétaire. Tranche : tous les refus jamais atteints d'`internal/hermeto`. Même extension par la session du choix « sans rejeu complet », même limite : seulement des fichiers `_test.go`. Liste : [`mutations-go-facade.txt`](resultats/mutations-go-facade.txt).

**Règle, précisée ici** : un essai seulement si le refus change autre chose que le texte. Le **code de sortie** compte comme autre chose : la façade promet ceux de Hermeto.

| Sans le refus (lu dans le code) | Refus |
|---|---|
| **La fonction accepterait l'entrée fautive (32)** | `cli.go`:137, 157, 170, 188, 239, 260 ; `config.go`:40, 44, 51 ; `fetch.go`:75, 83, 93, 109, 212, 288, 292, 319, 325, 347, 384, 392, 395, 446, 459, 539, 558 ; `input.go`:98, 104, 237, 248, 255, 263 |
| **closure planterait (4)** | `cli.go`:144, 232 ; `fetch.go`:198 (si la sortie contient déjà `bom.json` et `bom.spdx.json` ; sinon le code passe de 5 à 1), 315 |
| **Seul le code de sortie change (1)** | `cli.go`:180 (2 devient 4) |
| **Le texte seul change, pas d'essai (4)** | `fetch.go`:67, 71 ; `input.go`:71, 124 |
| **Inatteignable, pas d'essai (4)** | `input.go`:91 (un JSON qui commence par une accolade ou un crochet est un objet ou une liste) ; `fetch.go`:329 et 336 (aucune variable n'est posée deux fois avec deux valeurs), 370 (`env` n'écrit aucun lien) |

**Limites de ces essais, lues** : dans un vrai lancement, `cli.go`:137, 157 et 239 sont suivis d'un autre refus la plupart du temps ; `fetch.go`:319 et 325 ne sont atteignables que par la fonction seule (aucun type de la façade n'écrit ces familles, et la ligne 109 interdit `$` dans la sortie). `fetch.go`:212 est essayé avec rpm : avec generic, la ligne 558 refuserait juste après.

- **FH-1** : 37 refus passent à « tenu par `go test` », les 8 autres non. Confiance moyenne.
- **FH-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **FH-3** : 942 sites, aucun refus perdu, total entre 628 et 633 (des refus d'autres paquets peuvent être tenus en passant). **N-mutations restera non tenu.** Confiance moyenne.
- **FH-4** : les essais ne montrent pas d'autre défaut que ceux ci-dessous. Confiance moyenne.

**Sonde jetable jouée avant ce tri, contre le vrai Hermeto 0.64.0 de l'hôte**, sans réseau, sa résolution des paquets remplacée par un arrêt : 3 441 cas (entrées JSON, `--config-file`, `.build-config.json`, lignes de commande, `options.dnf`), où chaque valeur est remplacée par une valeur d'un autre type, ou ôtée. closure ne plante jamais. Témoin : 40 cas rejoués chacun dans son processus, 0 écart. Les 334 cas de `--config-file` de la première série, écrits en YAML en ligne, ne comptent pas : closure ne lit pas cette forme, qui a été refaite en blocs.

**Quatre défauts trouvés ainsi, non corrigés** (tout changement du code impose le rejeu complet) :
1. **`cli.go`:395 et 398, le plus sérieux** : `options.dnf.<dépôt>.baseurl` donné dans la requête **remplace** dans `hermeto.repo` l'adresse locale de la fermeture ; de même `name` pour un dépôt `hermeto-*`. Hermeto écrit toujours les siens. Une construction sans réseau échouerait ; avec réseau, dnf prendrait des paquets hors de la fermeture. Celui qui écrit la requête choisit cette adresse : ni un verrou ni les sources ne le peuvent.
2. **`cli.go`:391** : une valeur `options.dnf` avec un retour à la ligne est écrite telle quelle, ce qui ajoute des options ou une section à `hermeto.repo` ; Hermeto écrit une ligne de continuation. Une clé donnée deux fois à la casse près, ou une valeur avec un `%` seul, est écrite ; Hermeto s'arrête.
3. **`cli.go`:387** : `options.dnf.<dépôt>` qui n'est pas un dictionnaire est ignoré sans un mot ; Hermeto le refuse.
4. **`fetch.go`:77, 87, 97 à 99** : dans `.build-config.json`, `environment_variables`, `project_files` ou `options` d'un mauvais type sont lus comme absents ; Hermeto s'arrête. closure écrit elle-même ce fichier.

**Écarts sans effet sur ce qui est récupéré, notés seulement** :
- acceptés par closure, refusés par Hermeto : `mode`, `http.*` et `runtime.*` de `--config-file` (valeurs non contrôlées), une section vide ou `null`, un identifiant écrit sans guillemets (`0`, `true`) lu comme un texte, `include_summary_in_sbom: null`, `-f ""` et `--sbom-output-type ""` ;
- plus stricts que Hermeto : YAML en ligne, `{}` seul, `include_summary_in_sbom` en nombre ou en `yes`, `options: null`, `binary: null` de rpm, chemin relatif dans `project_files`, `--for-output-dir` avec une espace, identifiant de mandataire vide ;
- autre code de sortie quand les deux refusent : 8 au lieu de 4 (filtres `binary`, `options.ssl`, `gomod.environment_variables`, adresses de mandataire mal formées), 4 au lieu de 1 (`options` de rpm en booléen ou en nombre, YAML illisible), 1 au lieu de 4 (`.build-config.json` absent).

### Verdicts des 45 (passage du 2026-12-26, 15:20:00Z à 15:37:57Z ; écrit le 2026-12-26T15:38:44Z)

Un seul fichier d'essais change (`internal/hermeto/refusals_test.go`), rien d'autre dans `fermeture/`. Témoins verts, 0 KO : [journal](resultats/mutations-go-7.txt), [comparaison avec le passage précédent](resultats/mutations-go-7-comparaison.txt), [closure sans chaque refus](resultats/mutations-go-7-sans-refus.txt). Un calcul et une compilation étrangers au projet tournaient au lancement ; les témoins du banc, joués sous la même charge, n'ont aucun échec.

**629 refus sur 942 sont tenus (66,8 %)**, contre 591 : 560 par `go test`, 69 par les lecteurs seuls. **N-mutations reste non tenu** : 313 ne le sont pas (273 jamais atteints, 26 relayés, 14 atteints sans effet).

- **FH-1 tenue** : 37 refus tenus, les 8 autres non, un à un comme annoncé.
- **FH-2 tenue** : binaire recompilé `a1f65bbb…`.
- **FH-3 tenue** : mêmes 942 sites, aucun refus perdu, 629 pour 628 à 633 prédits. Un refus non visé est tenu en passant (`internal/environment/inject.go`:98).
- **FH-4 tenue** : les essais ne montrent pas d'autre défaut que les quatre du tri.

**Mesuré en neutralisant chacun des 37** : la fonction accepte l'entrée fautive 32 fois, plante 4 fois, et refuse une fois avec un autre code (`cli.go`:180, 4 au lieu de 2). Le tri lu dans le code est donc confirmé. Ces mesures valent pour la fonction seule, sauf `cli.go`:170, 188 et `fetch.go`:109, 198, 212, essayés par la commande ou par `FetchDeps` entière.

**Un essai corrigé après le banc** : celui de `fetch.go`:384. Son petit `.gz` gardait le chemin de sortie en clair, et la ligne 392 le refusait à sa place : l'essai ne tenait que le texte. Il emploie maintenant un fichier vraiment compressé. Ce refus rejoué seul : sans lui, le fichier est accepté. Le journal est celui d'avant la correction ; le relevé « sans chaque refus » est celui d'après, rejoué en entier.

**Essais confrontés au vrai Hermeto 0.64.0, avant le banc** (rien d'archivé que ce compte) : 32 entrées qu'il sait lire.
- Les 6 saines : toutes acceptées.
- Les 26 fautives : 24 refusées, dont 22 avec le même code. Les deux autres codes : 1 au lieu de 4 pour un YAML illisible et pour `options` en simple texte (Hermeto s'arrête sur une exception).
- Les 2 acceptées par Hermeto : chemin relatif dans `project_files`, espace dans le dossier de sortie. closure est plus stricte.
- Sans Hermeto pour juger : les essais de `prepare`, `injectCopies`, `genericLayout`, `rpmRepodata` et de `FetchDeps` au-delà de l'entrée. Ils ne tiennent que ce que closure doit refuser selon son propre code.

**Restent 8 refus sans essai** dans cette tranche : 4 dont seul le texte change, 4 inatteignables (lus).

**Non fait** : rejeu complet, mutants sur les bancs de récupération, correction des quatorze défauts (les dix d'avant, plus les quatre du tri ; la session recommande de corriger `baseurl` d'`options.dnf` avant d'employer la façade pour des rpm), les 273 refus jamais atteints, dont 200 dans `internal/closure`.

**Précisions après relecture (2026-12-26T15:41:37Z)**

- **Portée du défaut `baseurl`, d'abord mal écrite** (« avant toute mise en service rpm »). Il est dans la façade Hermeto, commande `inject-files`. Les tâches signées de closure appellent `closure fetch`, et aucune tâche ni pipeline du dépôt n'appelle `inject-files` : seuls des bancs le font. La pipeline `sample-app-rpm` fabrique un rpm à partir d'une fermeture Go ; elle n'est pas concernée.
- **« Ni un verrou ni les sources ne le peuvent », écrit au tri, n'est pas établi.** La façade prend la requête que son appelant lui donne, en texte ou dans un fichier. Un appelant qui la lirait dans le dépôt des sources laisserait les sources choisir l'adresse. Aucun appelant de ce projet n'existe pour le dire.
- **`name` d'un dépôt `hermeto-*`** : seulement lu au tri, mesuré depuis des deux côtés. closure garde le nom de la requête, Hermeto écrit toujours le sien.
- **Codes de sortie** : la façade reprend ceux de Hermeto sauf les écarts listés. Deux essais tiennent le code 4 là où Hermeto sort 1 sur une exception.
- **Écarts oubliés dans la liste du tri** : une valeur `options.dnf` en liste ou en dictionnaire est écrite en JSON, là où Hermeto emploie la forme de Python ; une valeur `null` est écrite `None`, là où Hermeto s'arrête ; une adresse de mandataire sans `https://` (`x`) et `gomod.environment_variables` sont refusées par closure (code 8) et acceptées par Hermeto.

## 79 refus « jamais atteints » essayables sans outil ni réseau (tri et prédictions écrits avant les essais, 2026-12-26T17:33:48Z)

Après « Continue » du propriétaire. Tranche : tous les refus jamais atteints de `cmd/closure` (1), `internal/network` (9) et `internal/regproxy` (7), et ceux de six fichiers d'`internal/closure` qu'un faux réseau suffit à atteindre (62) : `before.go`, `closure.go`, `deb.go`, `propose.go`, `settings.go`, `sources.go`. Même extension par la session du choix « sans rejeu complet », même limite : seulement des fichiers `_test.go`. Liste : [`mutations-go-coeur.txt`](resultats/mutations-go-coeur.txt). `sans_refus.sh` lit maintenant aussi les chemins `cmd/…`.

**Laissés de côté** : les 138 autres refus jamais atteints d'`internal/closure`, qui cherchent ou lancent un gestionnaire ou git, et les 56 refus des tranches précédentes, déjà triés sans essai.

**Même règle** : un essai seulement si le refus change autre chose que le texte. Une **requête de plus** compte comme autre chose.

| Sans le refus (lu dans le code) | Refus |
|---|---|
| **La fonction accepterait l'entrée fautive (50)** | `proxy.go`:41, 47, 282 ; `regproxy/settings.go`:77, 96, 104, 166, 170, 175 ; `before.go`:188, 458, 646 (deux adresses), 654 ; `closure.go`:159, 196, 205, 225, 237 ; `deb.go`:66, 77, 81, 104, 121, 128, 178, 181, 184, 191 ; `propose.go`:93, 124, 131, 149 ; `closure/settings.go`:59, 75, 82, 97, 108 ; `sources.go`:73, 89, 125, 139, 225, 230, 289, 472, 532, 537, 551, 567, 601 |
| **closure planterait (10)** | `cmd/closure/fetch.go`:37 ; `network.go`:135 ; `before.go`:174 ; `closure.go`:310 ; `deb.go`:164 ; `sources.go`:189, 406, 455, 465, 564 |
| **Une requête de plus, puis un autre refus (2)** | `sources.go`:59, 507 |
| **Le texte seul change, pas d'essai (14)** | `network.go`:173 ; `proxy.go`:223, 228 ; `before.go`:193, 485 ; `closure.go`:203 ; `deb.go`:73, 86, 173 ; `propose.go`:108 ; `sources.go`:171, 479, 521, 648 |
| **Inatteignable, pas d'essai (2)** | `network.go`:182 (chaque échec pose déjà une raison) ; `plan.go`:236 (un client neuf n'a aucun préfixe à contredire) |
| **Atteignable, pas d'essai pour son coût (1)** | `network.go`:177 : il faudrait servir plus de 1 Gio, gardé en mémoire à chaque mutant du paquet. Sans lui, la fonction rendrait un fichier coupé, que l'empreinte refuserait ensuite |

**Limites de ces essais, lues** : `closure.go`:205 et 237, `deb.go`:164 et `sources.go`:139 ne s'atteignent que par la fonction seule. Dans un vrai lancement, `sources.go`:532 est suivi du contrôle du complément ; `proxy.go`:41 et 47 d'un échec de la requête. `deb.go`:121 et 104 n'ont d'effet que si l'InRelease ne liste pas aussi `Packages` en clair.

- **CR-1** : 62 refus passent à « tenu par `go test` », les 17 autres non. Confiance moyenne.
- **CR-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **CR-3** : 942 sites, aucun refus perdu, total entre 690 et 696 (des refus d'autres fichiers peuvent être tenus en passant). **N-mutations restera non tenu.** Confiance moyenne.
- **CR-4** : les essais ne montrent pas d'autre défaut que les deux ci-dessous. Confiance moyenne.

**Sonde jetable jouée avant ce tri, contre l'oracle `fermer.py`** (son réseau remplacé par une table) : 5 795 cas pour les réglages, les modules Gradle, les dépôts Gradle en panne, les recettes conan, l'index PyPI et les propositions. closure ne plante jamais. Aucun écart pour Gradle (1 875 pannes combinées, 971 modules).

**Deux défauts mineurs trouvés ainsi, non corrigés** (tout changement du code impose le rejeu complet) :
1. **`before.go`:497** : dans l'index PyPI, un `filename` absent ou d'un mauvais type est lu comme vide, et le fichier est gardé. Une roue (`.whl`) entre alors sans `--wheels` ; l'oracle s'arrête. Son empreinte doit toujours être celle du verrou, et c'est l'index qui serait mal formé. Même faute que le défaut des champs secondaires d'un mauvais type.
2. **`closure/settings.go`:107** : si les sources sont la racine `/`, un réglage posé dedans est accepté ; l'oracle le refuse. Mesuré des deux côtés.

**Écarts sans effet sur ce qui est récupéré, notés seulement** :
- plus larges que l'oracle : un élément de l'index ou de la réponse PyPI qui n'est pas un dictionnaire est sauté, une adresse de fichier d'un mauvais type devient vide (refusée ensuite, « pypi: no URL ») ; une archive conan dont le contenu décompressé est vide est lue comme sans membre ;
- plus stricts : `python` des roues écrit `3.130` ou `3.1e0` en nombre, ou avec un chiffre non latin ; membre conan de type « contigu » ou au nom finissant par `/` ; `sha` d'un gem qui n'est pas un texte ;
- différent : le nombre `3.10` est gardé tel quel, l'oracle en fait 3.1.

### Verdicts des 79 (deux passages du 2026-12-26 : 17:36:12Z à 17:49:38Z, puis 17:50:28Z à 18:03:41Z ; écrit le 2026-12-26T18:04:13Z)

Quatre fichiers d'essais (`refusals_test.go` de `cmd/closure`, `network`, `regproxy`, `closure`), rien d'autre dans `fermeture/`. Témoins verts, 0 KO aux deux passages : [premier journal](resultats/mutations-go-8.txt) et [sa comparaison](resultats/mutations-go-8-comparaison.txt), [second journal](resultats/mutations-go-9.txt), [sa comparaison avec l'état d'avant la tranche](resultats/mutations-go-9-comparaison.txt), [closure sans chaque refus](resultats/mutations-go-9-sans-refus.txt).

**691 refus sur 942 sont tenus (73,4 %)**, contre 629 : 622 par `go test`, 69 par les lecteurs seuls. **N-mutations reste non tenu** : 251 ne le sont pas (211 jamais atteints, 26 relayés, 14 atteints sans effet).

- **CR-1 fausse au premier passage** : 60 refus tenus sur 62 annoncés. `before.go`:174 et `sources.go`:406 étaient atteints sans effet, par des essais trop faibles et un tri faux. Au second passage, essais renforcés, les 62 sont tenus et les 17 autres non.
- **CR-2 tenue** : binaire recompilé `a1f65bbb…`.
- **CR-3 fausse d'un refus au premier passage** (689 pour 690 à 696 prédits), 691 au second. Mêmes 942 sites, aucun refus perdu, aucun gagné sans être visé.
- **CR-4 tenue** : les essais ne montrent pas d'autre défaut que les deux du tri.

**Les deux essais renforcés après la mesure** : j'avais lu que closure planterait sans ces refus ; elle accepte.
- `before.go`:174 : l'essai donnait une empreinte, et la lecture du fichier (ligne 188) refusait à sa place avec le même texte. Sans empreinte, plus rien ne l'arrête.
- `sources.go`:406 : le lecteur de rpm rend ce qu'il a déjà lu avec l'erreur. Mon fichier de texte n'avait pas de nom, donc un autre refus suivait. Un rpm sans architecture, lui, serait écrit et inscrit.

**Mesuré en neutralisant chacun des 62** : la fonction accepte l'entrée fautive 52 fois, plante 8 fois, et envoie une requête de plus 2 fois. Ces mesures valent pour la fonction seule : dans un vrai lancement, un contrôle suivant peut encore arrêter l'entrée.

**Entrées d'essai confrontées à l'oracle, avant le premier passage** (rien d'archivé que ce compte) : 53, pour les réglages, les modules et dépôts Gradle, conan, l'index PyPI et les propositions. Les 10 saines acceptées, les 43 fautives refusées, aucun écart. **Sans juge** : deb, rpm, `network`, `regproxy`, `cmd/closure`, les règles communes d'une entrée (`closure.go`), les fichiers locaux, les noms npm partagés et la place du réglage dans les sources (mesurée à part contre l'oracle, par la sonde). Ces essais ne tiennent que ce que closure doit refuser selon son propre code.

**Corrigé** : le premier défaut du tri est à `before.go`:499, pas 497.

**Restent 17 refus sans essai** dans cette tranche : 14 dont seul le texte change, 2 inatteignables, 1 trop coûteux (lus).

**Non fait** : rejeu complet, mutants sur les bancs de récupération, correction des seize défauts (les quatorze d'avant, plus les deux du tri), les 211 refus jamais atteints, dont 138 d'`internal/closure` qui cherchent ou lancent un gestionnaire ou git et 73 triés sans essai.

**Précisions après relecture (2026-12-26T18:07:05Z)**

- **Les 138 refus laissés de côté dans `internal/closure` ne sont pas triés.** Écrire qu'ils « cherchent ou lancent un gestionnaire ou git » était trop affirmatif : c'est vrai des fichiers où ils sont, pas établi refus par refus. Une partie paraît atteignable avec les faux outils déjà présents dans les essais.
- **Défaut de l'index PyPI (`before.go`:499)** : mesuré jusqu'à l'appel de pip (la roue est gardée, puis closure cherche python3). Que pip la télécharge et qu'elle soit écrite est lu, pas mesuré. Le défaut est aussi un peu plus large : un nom vide est gardé quelle que soit la cible du réglage, donc aussi pour une roue qui ne lui convient pas (lu dans `retain`).
- **Écart oublié au tri, propositions PyPI** : quand un élément de `urls` n'a pas de `packagetype`, ou qu'un `sdist` n'a pas d'empreinte lisible, closure le saute et propose l'empreinte du `sdist` suivant. L'oracle refuse (10 cas) ou propose la valeur telle quelle (12 cas). Une proposition est toujours relue avant de servir.
- **Les 53 entrées jugées par l'oracle** ont été récrites en Python d'après les essais Go ; ce ne sont pas les mêmes octets. Les deux essais renforcés ensuite n'ont pas de juge.
- **Limite de `TestLocalFileUnreadableRefused`** : il est sauté en entier si les essais tournent en root. `before.go`:174 et 188 ne seraient alors plus tenus, sans que rien ne le dise. Le banc tourne en utilisateur ordinaire.
- **`network.go`:177** : « que l'empreinte refuserait ensuite » est lu, et ne vaut que pour les fichiers qui ont une empreinte. Un index ou un `config.json` coupé serait seulement analysé.

## 138 refus « jamais atteints » autour des gestionnaires et de git (tri et prédictions écrits avant les essais, 2026-12-26T18:46:42Z)

Après « Continue » du propriétaire. Tranche : les 138 refus d'`internal/closure` laissés de côté par la précédente. Même extension par la session du choix « sans rejeu complet », même limite : seulement des fichiers `_test.go`. Liste : [`mutations-go-outils.txt`](resultats/mutations-go-outils.txt).

**De faux outils, dans les essais seulement** : un script de shell tient la place de npm, pnpm, yarn, cargo, gem, mvn, go ou git, comme dans les essais déjà écrits. Il sert à montrer ce que closure fait d'un outil qui échoue ou qui rend autre chose. Rien ne change dans closure, qui lance toujours les vrais binaires. Ces essais ne prouvent donc rien sur le comportement des vrais gestionnaires.

**Même règle** : un essai seulement si le refus change autre chose que le texte. Un **paquet absent de la liste des refus** ou un **autre code de sortie** compte comme autre chose.

| Sans le refus (lu dans le code) | Refus |
|---|---|
| **La fonction accepterait (66)** | `after.go`:74, 95, 98 ; `cargo.go`:378, 401, 472 ; `gem.go`:86, 131, 136, 283 ; `git.go`:96, 132, 150, 158 ; `maven.go`:103, 297, 375, 381, 537, 606, 661 ; `npm.go`:104, 108, 114, 170, 358, 467, 487, 524, 728, 765, 771, 812, 878, 915, 926 ; `pip.go`:134 ; `pnpm.go`:144, 395, 499, 516, 551, 683, 687, 696, 712, 720, 726 ; `yarn.go`:154, 180, 255, 260, 336, 443, 454, 464, 560, 632 ; `yarn1.go`:228, 234, 388, 423, 428, 436, 445, 487 |
| **closure planterait (16)** | `after.go`:48, 54, 82, 90 ; `git.go`:53 ; `maven.go`:214 ; `npm.go`:320, 754, 807 ; `pip.go`:256 ; `pnpm.go`:716 ; `yarn.go`:195, 309, 581, 627 ; `yarn1.go`:99 |
| **Le paquet refusé manquerait à la liste des refus (22)** | `after.go`:396, 485 ; `cargo.go`:309, 318, 334 ; `gomod.go`:644, 668 ; `maven.go`:547, 579 ; `npm.go`:635, 646, 681, 689 ; `pnpm.go`:232, 239, 253, 280, 293 ; `yarn.go`:713 ; `yarn1.go`:297, 316, 348 |
| **La façade sortirait avec un autre code (1)** | `yarn.go`:244 : « non pris en charge » (8) au lieu de « rejeté » (5) |
| **Le texte seul change, pas d'essai (28)** | `after.go`:39, 71, 562 ; `cargo.go`:48, 173 ; `gem.go`:227, 236 ; `git.go`:121 ; `maven.go`:358, 367, 422 ; `npm.go`:93, 829 ; `pip.go`:189, 198 ; `pnpm.go`:110, 119, 505, 662 ; `yarn.go`:146, 150, 163, 236, 240, 301, 600 ; `yarn1.go`:383, 467 |
| **Inatteignable, pas d'essai (3)** | `after.go`:569 (l'empreinte vient d'être calculée sur le même zip) ; `cargo.go`:150 (deux archives de même sha256) ; `maven.go`:384 (`java` vient d'être trouvé) |
| **Atteignable, pas d'essai pour son coût (2)** | `gem.go`:461 et `pip.go`:371 : un fichier de plus de 1 Gio, lu en mémoire à chaque mutant |

**Limites de ces essais, lues** : `gem.go`:131, `pip.go`:256 et `maven.go`:214 (liste embarquée dans le binaire) ne s'atteignent que par la fonction seule. Accepter veut dire ici « la fonction rend un résultat » : un contrôle suivant, l'empreinte surtout, peut encore arrêter l'entrée.

- **CS-1** : les 105 refus essayés passent à « tenu par `go test` », les 33 autres non. Confiance moyenne : c'est la prédiction qui a échoué au premier passage de la tranche précédente.
- **CS-2** : le binaire recompilé reste `a1f65bbb…`. Confiance haute.
- **CS-3** : 942 sites, aucun refus perdu, total entre 794 et 802. **N-mutations restera non tenu.** Confiance moyenne.
- **CS-4** : les essais ne montrent pas d'autre défaut que celui qui suit. Confiance moyenne.

**Un défaut mineur trouvé pendant le tri, non corrigé (dix-septième)** : `npm.go`:687. Quand npm a tout rendu mais qu'une archive ne peut pas être inscrite (mesuré avec une dépendance https dont l'archive est illisible), celles déjà inscrites du même paquet restent comptées comme récupérées dans le SBOM et dans `closure.json`. Le cadrage de npm dit « tout ou rien », et yarn 1 marque bien toutes les entrées non closes. Le refus du paquet est inscrit, le SBOM dit `closure-complete: no` et le lancement est un échec : aucune archive non vérifiée n'entre. Chez npm comme chez yarn 1, le fichier déjà écrit reste sur le disque et dans la liste des fichiers.

### Verdicts des 138 (deux passages du 2026-12-26 : 18:50:29Z à 19:04:56Z, puis 19:06:10Z à 19:20:22Z ; écrit le 2026-12-26T19:21:23Z)

Un fichier d'essais (`internal/closure/refusals_tools_test.go`), rien d'autre dans `fermeture/`. Témoins verts, 0 KO aux deux passages : [premier journal](resultats/mutations-go-10.txt) et [sa comparaison](resultats/mutations-go-10-comparaison.txt), [second journal](resultats/mutations-go-11.txt), [sa comparaison avec l'état d'avant la tranche](resultats/mutations-go-11-comparaison.txt), [closure sans chaque refus](resultats/mutations-go-11-sans-refus.txt).

**801 refus sur 942 sont tenus (85,0 %)**, contre 691 : 732 par `go test`, 69 par les lecteurs seuls. **N-mutations reste non tenu** : 141 ne le sont pas (101 jamais atteints, 25 relayés, 15 atteints sans effet).

- **CS-1 fausse** aux deux passages. Au premier, 103 tenus sur les 105 annoncés, 105 au second. Et 3 des 33 laissés sans essai sont tenus en passant, parce que les essais vérifient aussi le texte : `after.go`:562, `npm.go`:93, `pnpm.go`:110.
- **CS-2 tenue** : binaire recompilé `a1f65bbb…`.
- **CS-3 tenue** : mêmes 942 sites, aucun refus perdu, 799 puis 801 (794 à 802 prédits). Deux refus gagnés sans être visés, `cargo.go`:39 et `tomlstrict.go`:376.
- **CS-4 tenue** : les essais ne montrent pas d'autre défaut que celui du tri.

**Quatre essais corrigés après la mesure**, vérifiés avec le refus coupé, puis le banc rejoué en entier :
- `pip.go`:134 et `yarn.go`:581, jamais atteints : j'avais confondu la ligne avec une voisine au texte identique, déjà tenue.
- `maven.go`:606 et `npm.go`:765, tenus, mais par un cas où un autre refus suivait : ils ne montraient pas l'acceptation annoncée.

**Mesuré en neutralisant chacun des 108 tenus** :

| Effet | Refus |
|---|---|
| Accepte (dont `maven.go`:537 et 661, vus par un lancement entier sans aucun refus) | 66 |
| Plante | 16 |
| Le paquet refusé manque à la liste, qui garde le refus de ses entrées | 13 |
| Le paquet refusé manque à la liste, qui est alors vide | 9 |
| Autre code de sortie | 1 |
| Texte seul | 3 |

**La liste vide (9)** : `after.go`:396, 485 ; `gomod.go`:644, 668 ; `maven.go`:579 ; `npm.go`:681, 689 ; `yarn.go`:713 ; `yarn1.go`:348. Pour go et yarn 2+, c'est vu par un lancement entier : cette inscription est, dans le cas essayé, la seule trace de l'échec de l'outil. Le projet yarn 2+ essayé n'a aucune dépendance de registre. Pour les autres, la fonction est appelée seule, et un lancement entier ajouterait les refus des entrées pour Maven, npm et yarn 1 (lu).

**Ce que ces essais ne disent pas** : rien sur les vrais gestionnaires, tenus par les bancs de récupération. Aucun n'a de juge : l'oracle ne lance pas ces outils, et les refus tenus sont ceux que closure s'impose.

**Restent 30 refus non tenus dans cette tranche** : 25 dont seul le texte change, 3 inatteignables, 2 trop coûteux (lus).

**Non fait** : rejeu complet, mutants sur les bancs de récupération, correction des dix-sept défauts. Il ne reste aucun refus jamais atteint qui ne soit trié : les 101 l'ont tous été, sans essai utile trouvé.

**Précisions du 2026-12-26T19:27:04Z, après relecture** (docs seules, aucun chiffre du banc ne change) :
- **« Aucun n'a de juge » était faux** pour `locksIn` et `GoVendor`, que l'oracle a aussi (`locks_dans`, `vendor_go`). Leurs 12 entrées d'essai lui ont été données après coup (rien d'archivé que ce compte) : mêmes 3 acceptées, mêmes 9 non acceptées. Sur un zip de méthode inconnue, l'oracle plante là où closure refuse proprement. La récupération git de l'oracle n'a pas été confrontée ; je n'ai pas cherché d'autre fonction commune.
- **Cargo nomme le paquet refusé `cargo .`** (type et dossier), pas par son PURL comme les autres types le font quand ils le trouvent : `cargo.go`:283 ne cherche pas de PURL. J'avais d'abord attendu `pkg:cargo/p@0.1.0` et changé l'essai. Nom moins parlant, sans autre effet constaté.
- **Écart relevé chez go, non compté comme défaut** : quand go manque ou échoue, le SBOM et `closure.json` ne citent que le module principal. Les modules de `go.sum` n'y sont pas du tout, ni comme récupérés, ni comme refusés, ni au journal, alors que cargo et npm les gardent marqués refusés. Le cadrage de gomod prévoit de ne pas les dire « non téléchargés » ; il ne dit pas s'ils doivent manquer au SBOM. Rien n'est déclaré à tort : `closure-complete: no` et le refus sont écrits. À trancher avec la correction des dix-sept défauts.
- **CS-4** ne tient donc que si cet écart n'est pas un défaut.
- **Dix-septième défaut** : mesuré avec un remplaçant de npm. Le vrai `npm ci`, qui déballe les archives, échouerait sans doute avant (non mesuré).
- **Maven** : l'essai du lancement entier remplace la liste épinglée du greffon ; il ne dit rien de la vraie.
- **Outils du système** : ces essais appellent `cp`, `mkdir`, `ln`, `sed` et `cat`. `go test` n'est lancé que sur l'hôte (`rejeu_final.sh` et le banc des mutations) ; dans un bac à sable sans eux, ils échoueraient.
