# Chapitre C14 : verdicts

Mesures du 2026-12-05 (`date -u`). Cadrage, additif sur les caractères et prédictions : [cadrage-c14.md](cadrage-c14.md).

| Étape | Commit | Heure |
|---|---|---|
| Choix « C14 (Recommandé) » (relevé 22:15:29Z), mesure avant code (banc `c14_sous_dossiers.sh`, binaire `c9ff72b7`), cadrage et prédictions K1 à K8 | `a8e1c4d8` | 22:19:09Z |
| Code (rangement `files/<filename>`, refus adresse partagée et fichier-dossier, façade), tests avec témoins, banc après code (binaire `b4cb7869`), banc branché dans le rejeu | `217a95e8` | 22:23:12Z |
| Cas de caractères mesurés sur les deux binaires (espace, `=`, accent, parenthèse, tabulation), question au propriétaire | `bf29c716` | 22:43:24Z |
| « Tout sauf contrôle » (relevé 22:50:35Z), additif au cadrage et prédictions K9 à K14 | `b38d8db9` | 22:50:59Z |
| Règle des caractères sous `files/`, témoins, banc (binaire `96c7d6fd`), SBOM, verrous sans sous-dossier ; SBOM du banc branchés dans le rejeu | `eee9af2e` | 22:53:55Z |
| Rejeu final 21 (de 22:54:21Z à 23:18:35Z), verdicts, additif ADR | le commit qui suit | |

## Ce qui change

- **Rangement natif** : un artefact par adresse de `artifacts.lock.yaml` est écrit sous `files/<filename>`, le `filename`
  nettoyé (`a//x.bin` donne `a/x.bin`) avec ses sous-dossiers, comme Hermeto sous `deps/generic/`. Le nom et le PURL restent le
  nom final (comme Hermeto), et `closure read` ne montre pas le chemin. L'oracle garde le nom final (`fichiers/<nom>`) : écart
  voulu.
- **Deux refus nouveaux avant tout téléchargement**, sur l'ensemble des paquets generic de l'entrée : une même adresse donnée
  par des artefacts de chemins différents (« address shared by different artifacts », Hermeto refuse « Duplicate
  download_urls ») ; un chemin qui est aussi le dossier d'un autre (« path is both a file and a directory », Hermeto échoue à
  l'écriture). La façade refuse aussi le second (code 5), noms maven compris, au lieu de planter (code 1).
- **Caractères sous `files/`** : tout caractère sauf les caractères de contrôle (Unicode Cc) et l'UTF-8 invalide, sans segment
  vide, `.` ou `..`, à l'écriture et à la relecture de `closure.json`. Les autres arbres gardent la liste de l'oracle. Des noms
  finals refusés avant C14 (`x b.bin`, `x(1).bin`) sont admis : nouvel écart voulu avec l'oracle.

## Verdicts

| N° | Verdict | Source |
|---|---|---|
| K1 | **Tenue.** `seul` : closure code 0, `files/outils/sous/x.bin` ; façade `deps/generic/outils/sous/x.bin` (lien du précédent), comme Hermeto ; PURL `pkg:generic/x.bin?…` inchangé | [c14-apres-1](resultats/c14-apres-1.txt), [c14-apres-4](resultats/c14-apres-4.txt) |
| K2 | **Tenue.** `deux-contenus`, `meme-contenu`, `plat-et-sous` : closure code 0, deux fichiers à leurs sous-dossiers ; façade code 0, mêmes fichiers et tailles sous `deps/generic/` que Hermeto | idem |
| K3 | **Fausse dans sa forme.** `meme-url` : closure code 2, rien d'écrit, mais **un** refus et non deux : la lecture fusionne les deux lignes (même PURL, même adresse, même empreinte) en une entrée, qui est refusée (« address shared… »). Même mécanisme que le cas des licences de C13. Façade code 5 comme avant ; Hermeto code 14 | idem |
| K4 | **Tenue.** `fichier-dossier` : closure code 2, deux refus « path is both a file and a directory in artifacts.lock.yaml: files/a », rien d'écrit ; façade code 5 « file name is also a directory: a », avant tout téléchargement | idem |
| K5 | **Tenue.** `points` : closure code 2 (« path shared… files/a/x.bin ») ; façade code 5 comme avant. `double-barre` : closure `files/a/x.bin` | idem |
| K6 | **Tenue.** `TestSubdirectories` (11 cas, deux ordres du verrou, sorties égales), `TestGenericNames` (3 cas nouveaux), `closure read` sans le chemin. **Témoins** : rangement neutralisé, contrôle d'adresse neutralisé, contrôle fichier-dossier neutralisé, contrôle de la façade neutralisé : chacun fait échouer les tests | `go test` |
| K7 | **Tenue.** `generic_sbom.sh` : seul le cas `sous-dossier` change (natif `deps/files/outils/is-number.tgz`, façade de même) ; ses SBOM, relus dans le dossier du rejeu 21, nomment `is-number.tgz` avec les mêmes PURL qu'au rejeu 20 (closure et façade `pkg:generic/is-number.tgz?download_url=…`, Hermeto avec `checksum` en plus) ; `c13_ordre.sh` : lignes de closure inchangées (celles de l'oracle varient, comme attendu) ; 16 paquets de tests Go ; pièce R 43 sur 43 ; 432 sur 432 ; lecteurs 251/0/1/0 et 13 980/0/19/15 ; arêtes rpm 217 sur 222, comme au rejeu 20 | rejeu final 21 |
| K8 | **Tenue.** Rejeu final 21 sur `eee9af2e`, de 22:54:21Z à 23:18:35Z, binaire `96c7d6fd`, **aucun KO** ([resultats/rejeu-final-21.log](resultats/rejeu-final-21.log)). Différences avec le rejeu 20 (heures, dossiers et empreintes neutralisés) : voir la liste sous le tableau | rejeu final 21 |
| K9 | **Tenue.** `espace-dossier`, `egal-dossier`, `accent-dossier` : closure code 0 (`files/a b/x.bin`, `files/a=b/x.bin`, `files/é/x.bin`) ; façade code 0, `deps/generic/` égal à Hermeto ; PURL `pkg:generic/x.bin?…` | [c14-apres-4](resultats/c14-apres-4.txt) |
| K10 | **Tenue.** `espace-nom`, `parenthese-nom` : closure code 0 (`files/x b.bin`, PURL `x%20b.bin` ; `files/x(1).bin`, PURL `x%281%29.bin`) ; façade code 0, comme Hermeto. Banc ponctuel `c14_noms.sh` (hors rejeu, 23:21:48Z-23:21:56Z) : noms finals `é.bin`, `x%41.bin`, `x#1.bin`, `x?1.bin`, `x&1.bin`, `x=1.bin`, et un nom tiré d'une adresse encodée (`ant%2Dlauncher-1.10.14.jar`, non décodé) : rangement et PURL du composant égaux entre closure, façade et Hermeto (Hermeto ajoute `checksum`, écart déjà connu) ([c14-noms-1](resultats/c14-noms-1.txt)) | idem, [c14-noms-1](resultats/c14-noms-1.txt) |
| K11 | **Tenue.** `tab-nom` : closure code 2 et façade code 5 (« unexpected file name: 'files/x\tb.bin' ») ; Hermeto code 0 | idem |
| K12 | **Tenue avant le rejeu** : SPDX natif 14 documents sans faute sur 14, CycloneDX 24 valides sur 24 (natif et façade) ([c14-sbom-1](resultats/c14-sbom-1.txt)). SPDX de la façade pour `x b.bin`, `x(1).bin`, `é/x.bin` : identifiants nettoyés (`SPDXRef-Package-x-b.bin-1`), et les trois mêmes fautes que le témoin sans caractère nouveau (`generic_e2e` du rejeu 20 : nom du document vide, `documentNamespace` `NOASSERTION`, racine sans nom, format Hermeto que mobster complète) ([c14-sbom-facade-spdx-1](resultats/c14-sbom-facade-spdx-1.txt)). Au rejeu : SPDX 59 sans faute sur 59 (45 + 14 du banc C14) et CycloneDX 69 valides sur 69 (45 + 24) | banc, rejeu 21 |
| K13 | **Tenue.** `TestSafeRelFiles`, `TestReadClosureFiles`, deux cas de `TestSubdirectories`. **Témoins** : branche `files/` neutralisée, puis contrôle des caractères de contrôle neutralisé : les trois tests échouent chaque fois | `go test` |
| K14 | **Tenue.** `generic_e2e` et `generic_e2e_maven` : `closure.json`, `bom.json` et `deps/` (chemins et sommes) identiques entre `c9ff72b7` et `96c7d6fd` ; SPDX identique ou différent seulement par `created` | [c14-plat-1](resultats/c14-plat-1.txt) |

Différences avec le rejeu 20 :
- le commit, et les deux « source : commit » de `konflux_e2e.sh` ;
- la durée affichée par yarn (Y1) ;
- le message pnpm de Hermeto, qui nomme `devlib` (rejeux 18 à 21 : `prodlib`, `devlib`, `prodlib`, `devlib` ; cause non
  établie) ;
- les lignes de l'oracle du banc C13 (2 sorties sur 4 pour `doublon-url`, 2 sur 4 pour `meme-contenu`), instables par
  construction ;
- le cas `sous-dossier` de `generic_sbom.sh` (K7) ;
- la nouvelle section du banc C14, égale au relevé [c14-apres-4](resultats/c14-apres-4.txt) au chemin du dossier près ;
- les totaux SPDX et CycloneDX (K12).

## Constats et limites

- **Hermeto, `fichier-dossier`** : sa ligne n'est pas stable (`deps/` vide aux deux mesures d'avant, `deps/generic/a/x.bin`
  après) ; elle dépend de son ordre de téléchargement. Elle ne se compare pas d'un rejeu à l'autre.
- **`point`** (filename « . ») : inchangé par C14. closure refuse à la lecture (code 1 natif, « entry without a name », code 5
  façade) ; Hermeto écrit `deps/generic` comme un fichier (code 0).
- **Vrai doublon** (lignes identiques) : toujours admis en natif (décision C13), là où Hermeto le refuse (mesuré dans
  `c14_noms.sh` : « Duplicate download_urls » et « Duplicate filenames », code 14) et la façade aussi (code 5).
- **Refus d'adresse partagée sur tous les paquets generic de l'entrée** : sans test à plusieurs paquets ni mesure Hermeto
  sur ce cas ; ce que fait Hermeto de deux verrous qui donnent la même adresse n'est pas connu.
- **Refus de caractère après téléchargement** : un nom à caractère de contrôle est refusé à l'écriture, comme l'était un nom
  hors liste avant C14 ; la façade le refuse donc après le téléchargement.
- **Caractères de contrôle** : Hermeto les admet (tabulation mesurée) ; closure les refuse, ses sorties et ses journaux se
  lisant ligne à ligne.

## Choix de session (validés)

- Adresse partagée refusée sur l'ensemble des paquets generic de l'entrée (et non verrou par verrou comme Hermeto).
- Vrai doublon toujours admis en natif (inchangé depuis C13).
- Caractère de contrôle refusé après téléchargement, et non avant.
- Règle exacte sous `files/` : refus des caractères Unicode Cc et de l'UTF-8 invalide, des segments vides, `.` et `..` ; tout
  le reste admis.
- `closure read` ne montre pas le chemin sous `files/` (la sortie reste comparable à l'oracle) ; il n'apparaît qu'à
  `fetch`, dans `closure.json`.

## Erreurs de ma part pendant le chapitre

- **K3 mal prédite** : « les deux refusés » alors que la lecture fusionne les deux lignes ; c'est le mécanisme déjà vu au cas
  des licences de C13, que j'aurais dû appliquer.
- **Régression des caractères non prévue** : le cadrage n'avait pas vu que les dossiers passeraient désormais par la liste de
  l'oracle (`a b/`, `a=b/`, `é/` refusés depuis C14). Relevée par le conseiller avant le rejeu, mesurée, puis soumise au
  propriétaire.
- **Heure estimée dans un brouillon du cadrage** (« relevé à 22:13Z environ ») : retirée avant le commit ; l'heure n'avait pas
  été relevée.

## Validation du propriétaire

« Je valide (Recommandé) » (relevé `date -u` lancé juste après la réponse : 23:22:56Z) : les quatre choix de session
ci-dessus sont validés, et la prédiction K3 manquée est connue du propriétaire. C14 est clos, sans code en plus ni rejeu 22.
