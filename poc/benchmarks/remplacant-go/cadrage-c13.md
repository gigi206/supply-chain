# Chapitre C13 : cadrage

Ouvert le 2026-12-05 sur « C13 (Recommandé) », en réponse à « Que fait-on ensuite pour closure ? ». Écrit avant tout code.

## Le défaut

`closure fetch` lance huit téléchargements à la fois (`Launch`, `closure.go`). `Write` retient le premier contenu arrivé pour un
chemin de `deps/`. Le second arrivé est refusé (« two contents for … ») s'il diffère, ou fusionné s'il est égal. L'oracle
(`fermer.py`, l. 616-633 et 880) a la même structure : c'est lu, et mesuré pour `doublon-url`.

Mesure avant code : banc `banc/c13_ordre.sh`, 8 passages par outil, binaire `6693617d` (code de `39efd5a8`, égal à `a4bd34af`
pour `fermeture/`, README excepté), commit `16fe74b2`, [resultats/c13-avant-1.txt](resultats/c13-avant-1.txt).

| Cas | closure | oracle |
|---|---|---|
| `doublon-url` : deux contenus, même `filename` | 1 sortie sur 8 (ant-launcher gardé) ; le constat C13 en avait vu deux | 2 sorties sur 8 : 6 gardent ant-launcher, 2 gardent is-number |
| `meme-contenu` : même archive par deux hôtes relus, même empreinte | 4 sorties de `closure.json` sur 8 : l'adresse gardée change, et un PURL est perdu 2 fois sur 8 ; `bom.json` est stable | 2 sorties sur 8 (l'adresse gardée change) ; perte de PURL non observée |
| `doublon` : le même artefact deux fois | 1 sortie sur 8 | 1 sortie sur 8 |

**Second symptôme, lu dans le code** : `Write` ajoute la ligne de `Files` après avoir relâché le verrou (`closure.go`, fin de
`Write`). Un second écrivain de même contenu qui arrive entre les deux ne trouve aucune ligne à compléter, et ses PURL sont
perdus. L'adresse et la preuve gardées sont celles du premier arrivé.

**Population exposée dans le rejeu 19** : sur les 222 `closure.json` du dossier, 2 fichiers sur 25 555 portent plusieurs PURL.
Ce sont deux dépôts git de cargo (`git.go`, sérialisé par dépôt). Aucune des 43 fermetures de la pièce R ne montre le cas
générique. C'est une borne inférieure : une adresse perdue ne se voit pas dans la sortie.

## Décisions du propriétaire

Réponses à deux questions (relevé `date -u` à 21:16:36Z) :

- « Tous refusés (Recommandé) », pour deux artefacts generic qui écrivent le même chemin avec deux empreintes différentes.
  L'option du chapitre disait « ordre du verrou » ; la question l'a rappelé.
- « Refuser les deux (Recommandé) », pour le même contenu servi par deux adresses : un `filename` nomme un seul artefact.
  Seul le vrai doublon reste admis (même entrée lue, au champ près).

## Ce qui change

**Lot A, la course de `Write`, tous types.** La ligne de `Files` est créée sous le verrou, au premier écrivain, puis ajoutée
une fois le fichier écrit. Chaque écrivain de même contenu y fusionne ses PURL, même si le fichier n'est pas encore écrit.
L'adresse et la preuve gardées sont la plus petite paire (adresse, preuve) dans l'ordre des octets, quel que soit l'ordre
d'arrivée. Le refus « two contents » reste, comme filet.

**Lot B, deux artefacts de `artifacts.lock.yaml` sur un même chemin.** Le contrôle a lieu avant tout téléchargement, au
fetch et non à la lecture : `closure read` et `diff_lecteurs` ne changent pas.
- Les entrées des paquets `generic` sont relues seules.
- Leur chemin de sortie est calculé par les fonctions qui écrivent :
  - `files/<nom>` pour un artefact par adresse (`generic()`) ;
  - `maven/<groupe>/<artefact>/<version>/<fichier>` pour un artefact maven (`maven()`).
- Un chemin partagé par des entrées qui ne sont pas toutes identiques fait refuser toutes les entrées qui l'écrivent. L'identité
  compte tous les champs de l'entrée lue : adresse, empreintes, nom, champs déclarés de `closure-1.0`, qualificatifs.
- La raison ne dépend pas de l'ordre : « path shared by different artifacts of artifacts.lock.yaml: <chemin> ».
- Aucun fichier n'est écrit pour ce chemin. Le précédent est `npmCollisions` (oracle : `collisions_npm`).
- Une entrée d'un autre verrou qui écrirait le même chemin par les mêmes fonctions (un `maven` de maven-lockfile, par
  exemple) est refusée aussi, puisque le chemin est ambigu.

**Hors chapitre, en limites (lot C).** Ailleurs que dans `artifacts.lock.yaml`, deux contenus pour un même chemin restent
tranchés par l'ordre d'arrivée, avec le refus « two contents » comme seul filet. Voici les dix appels de `Write` :

| Appel | Chemin | Deux contenus possibles ? |
|---|---|---|
| `deb.go:52` | `InRelease` d'un dépôt | oui, si deux entrées épinglent deux `InRelease` pour le même dépôt |
| `deb.go:89` | index nommé d'un dépôt | oui, par la même voie |
| `deb.go:93` | index `by-hash` | non : le chemin porte l'empreinte |
| `git.go:174` | archive recalculée d'un commit | non : même commit, même archive (sérialisé par dépôt) |
| `sources.go:28` (`writeEntry`) | celui de chaque type qui passe par lui : deb, npm, pypi, cargo, golang, gem, maven, nuget, composer, generic, rpm | oui quand le chemin ne porte pas l'empreinte et que deux entrées différentes y mènent (deux adresses pour un même nom de fichier, par exemple). generic sans `Props` et maven sont couverts par le lot B, mais seulement entre artefacts de `artifacts.lock.yaml` |
| `sources.go:128` (`yarn`) | archive npm de yarn | oui, si le même nom et la même version viennent de deux adresses |
| `sources.go:276` (`writeGradle`) | fichier Gradle sous `maven/` | oui, si deux dépôts servent deux contenus sous le même nom |
| `sources.go:342` (`nuget`) | paquet NuGet | oui, de la même façon |
| `sources.go:679` (`conan`) | fichier de recette conan | peu probable : le chemin porte la révision de la recette, contrôlée par son manifeste ; non mesuré |
| `after.go:364` | `.mod` de Go | non : contrôlé par h1 pour un module et une version |

Une résolution générale après coup demanderait de savoir quelle entrée a écrit quel chemin. Le PURL ne le dit pas :
deux artefacts `closure-1.0` peuvent déclarer le même, deb et `after.go` écrivent sans PURL, et conan écrit plusieurs
fichiers par entrée.

## Prédictions

| N° | Prédiction | Jugée par |
|---|---|---|
| K1 | `doublon-url` : code 2. Les deux entrées sont refusées avec la raison « path shared… files/x.bin », et rien n'est écrit sous `deps/`. 8 sorties identiques sur 8 | `c13_ordre.sh` |
| K2 | `meme-contenu` : la même chose que K1 | `c13_ordre.sh` |
| K3 | `doublon` : sortie identique au bit près à `c13-avant-1` (`bom.json` `5787e7d9386a`, mêmes fichiers, mêmes refus) | `c13_ordre.sh` |
| K4 | Un test Go appelle `Write` dans les deux ordres, avec deux adresses et le même contenu, puis avec deux contenus. Avec le même contenu, la ligne de `Files` est identique dans les deux ordres : plus petite adresse, union des PURL | `go test` |
| K5 | Un test Go de `Fetch`, avec un réseau simulé, rend K1 et K2 ; le vrai doublon passe | `go test` |
| K6 | `generic_sbom.sh` : seule la section `doublon-url` change, et seulement pour closure : la façade (code 5) et Hermeto (code 14) ne bougent pas. `generic_etendu.sh` ne change pas : ses chemins diffèrent, y compris pour le cas « même PURL déclaré » | rejeu |
| K7 | Pièce R à 43 sur 43 ; 432 valeurs sur 432 ; lecteurs 251/0/1/0 et 13 980/0/19/15 ; les autres bancs restent égaux au rejeu 19, aux heures et chemins près | rejeu final 20 |
| K8 | Rejeu final 20 sans KO ; la ligne `doublon-url` n'est plus neutralisée dans la comparaison avec le rejeu 19 : elle change une fois (K1), puis doit rester stable | rejeu final 20 |

Rien n'est mesuré sur la course elle-même par un banc à N passages : avant le correctif, closure gardait déjà la même sortie
8 fois sur 8 pour `doublon-url`. Ce sont les tests K4 et K5 qui jugent l'ordre.
