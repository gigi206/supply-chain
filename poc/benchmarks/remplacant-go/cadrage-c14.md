# Chapitre C14 : cadrage

Ouvert le 2026-12-05 sur « C14 (Recommandé) », en réponse à « Par quel chapitre du remplaçant closure continuer ? » (relevé
`date -u` juste après la réponse : 22:15:29Z). Écrit avant tout code.

## Le constat

Le lecteur de `artifacts.lock.yaml` garde le nom final du `filename` (`FinalName`), et le rangement natif écrit
`files/<nom final>` (`genericRel`, `sources.go`). Deux `filename` différents (`a/x.bin`, `b/x.bin`) mènent donc au même
chemin. Depuis C13, ce chemin partagé fait refuser les deux artefacts, même quand ils ont le même contenu. Hermeto 0.64.0
range sous `deps/generic/<filename>` et garde les sous-dossiers. L'oracle garde lui aussi le nom final
(`verrous/autres.py` l. 318, `fermer.py` l. 793 : `fichiers/<nom>`) : garder les sous-dossiers est un **écart voulu** avec
l'oracle.

## Mesure avant code

Banc `banc/c14_sous_dossiers.sh`, binaire `c9ff72b7` (celui du rejeu 20, code de `be429bc4`), Hermeto 0.64.0, avec réseau,
22:17:29Z-22:17:37Z, [resultats/c14-avant.txt](resultats/c14-avant.txt).

| Cas | closure natif | façade | Hermeto 0.64.0 |
|---|---|---|---|
| `seul` : `outils/sous/x.bin` | code 0, `files/x.bin` | code 0, `deps/generic/outils/sous/x.bin` | code 0, `deps/generic/outils/sous/x.bin` |
| `deux-contenus` : `a/x.bin`, `b/x.bin` | code 2, les deux refusés (« path shared ») | code 5, même refus | code 0, les deux fichiers |
| `meme-contenu` : même archive par deux hôtes | code 2, les deux refusés | code 5 | code 0, les deux fichiers |
| `meme-url` : même adresse, `a/x.bin` et `b/x.bin` | code 0, un seul fichier `files/x.bin` (entrées fusionnées) | code 5, « download address given twice » | code 14, « Duplicate download_urls » |
| `plat-et-sous` : `x.bin` et `a/x.bin` | code 2, les deux refusés | code 5 | code 0, `x.bin` et `a/x.bin` |
| `fichier-dossier` : `a` et `a/x.bin` | code 0, `files/a` et `files/x.bin` | **code 1**, « mkdir …/deps/generic/a: not a directory » (plantage, pas un refus) | code 15, « Could not download » (échec à l'écriture) |
| `points` : `a/./x.bin` et `a/x.bin` | code 2, les deux refusés | code 5, « file name given twice » | code 14, « Duplicate filenames » |
| `double-barre` : `a//x.bin` | code 0, `files/x.bin` | code 0, `deps/generic/a/x.bin` | code 0, `deps/generic/a/x.bin` |

- **PURL** : Hermeto garde le nom final dans le PURL (`pkg:generic/x.bin?…`), même avec un sous-dossier. closure aussi. Le
  chapitre ne change donc pas les SBOM, seulement le rangement de `deps/files/`.
- **Corpus** : aucun `filename` à sous-dossier dans les 43 `artifacts.lock.yaml` de `~/.cache/supply-chain-argo-l3` et
  `~/.cache/supply-chain-poc`, dossiers de rejeu exclus (`find … | xargs grep filename: | grep -c /` rend 0 ; heure non
  relevée). La pièce R et le banc des lecteurs ne devraient pas bouger.
- **Défaut de la façade** trouvé en passant : `fichier-dossier` la fait planter (code 1) au lieu de refuser.

## Ce qui change

1. **Lecteur** : une entrée generic par adresse garde, dans un champ nouveau de `Entry` (`File`), son `filename` nettoyé
   (`path.Clean`), ou le nom final de l'adresse sans `filename`. Le nom de l'entrée (`Name`), donc le PURL, ne change pas.
   `File` n'est pas écrit par `closure read` (`EntryJSON`) : la sortie de lecture reste comparable à l'oracle.
2. **Rangement natif** : `genericRel` écrit `files/<File>` au lieu de `files/<Name>`, pour les entrées sans `Props` (les seules
   de `artifacts.lock.yaml`). conan, cmake et meson ne changent pas.
3. **Contrôles avant téléchargement** (`artifactsShared`), tous les artefacts concernés refusés, rien d'écrit :
   - chemin partagé par des artefacts différents (C13, inchangé ; `a/./x.bin` et `a/x.bin` en font partie) ;
   - **même adresse** donnée par des artefacts différents (`meme-url`) : refusés tous, comme Hermeto et la façade. Sans ce
     contrôle, la fusion des entrées garderait un seul des deux chemins sans le dire ;
   - **un chemin qui est aussi un dossier** d'un autre (`a` et `a/x.bin`) : refusés tous, au lieu d'un échec à l'écriture.
   Un vrai doublon (lignes identiques) reste admis (décision C13), là où Hermeto le refuse (« Duplicate download_urls »).
4. **Façade** : `genericNames` refuse aussi un nom qui est le dossier d'un autre (code 5 au lieu du plantage code 1), artefacts
   maven compris, puisque leurs noms se mêlent sous `deps/generic/`.

## Prédictions

| N° | Prédiction | Juge |
|---|---|---|
| K1 | `seul` : closure code 0, `files/outils/sous/x.bin` ; façade `deps/generic/outils/sous/x.bin` (lien vers le précédent) ; PURL inchangés | `c14_sous_dossiers.sh` |
| K2 | `deux-contenus`, `meme-contenu`, `plat-et-sous` : closure code 0, deux fichiers sous `files/` à leurs sous-dossiers ; façade code 0, mêmes fichiers sous `deps/generic/` que Hermeto, tailles égales | `c14_sous_dossiers.sh` |
| K3 | `meme-url` : closure code 2, les deux refusés (« address shared… »), rien d'écrit ; façade code 5 comme avant | `c14_sous_dossiers.sh` |
| K4 | `fichier-dossier` : closure code 2, les deux refusés (« path is both a file and a directory… »), rien d'écrit ; façade code 5 avant tout téléchargement | `c14_sous_dossiers.sh` |
| K5 | `points` : closure code 2 (« path shared… files/a/x.bin ») ; façade code 5 comme avant. `double-barre` : closure `files/a/x.bin` | `c14_sous_dossiers.sh` |
| K6 | Tests Go : rangement `files/<File>`, refus `meme-url` et `fichier-dossier`, vrai doublon admis, `closure read` inchangé (pas de `File` dans la sortie) | `go test` |
| K7 | Rejeu final 21 : `generic_sbom.sh` ne change que pour le cas `sous-dossier` (rangement natif `deps/files/outils/is-number.tgz`, et la façade de même), SBOM inchangés ; `c13_ordre.sh` inchangé ; pièce R 43/43 ; 432/432 ; lecteurs 251/0/1/0 et 13 980/0/19/15 | rejeu final 21 |
| K8 | Rejeu final 21 sans KO | rejeu final 21 |

## Coût

Un rejeu final (environ 21 Go et 26 min) après effacement du dossier du rejeu 20 et relevé de `df`. Le banc
`c14_sous_dossiers.sh` est branché dans `rejeu_final.sh` (réseau, quelques secondes).
