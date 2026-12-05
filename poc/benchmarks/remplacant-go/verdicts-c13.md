# Chapitre C13 : verdicts

Mesures du 2026-12-05 (`date -u`). Cadrage, décisions et prédictions : [cadrage-c13.md](cadrage-c13.md).

| Étape | Commit | Heure |
|---|---|---|
| Mesure avant code (banc `c13_ordre.sh`, binaire `6693617d`) | `16fe74b2` | 21:15:22Z |
| Décisions du propriétaire (relevé 21:16:36Z), cadrage et prédictions K1 à K8 | `70c70117` | 21:18:37Z |
| Code (lots A et B), tests K4 et K5 avec témoin, banc après code (binaire `c9ff72b7`) | `d53a506a` | 21:21:44Z |
| Banc C13 branché dans le rejeu final | `02368758` | 21:21:58Z |
| Verdicts, additif ADR | `7aa8e8e1`, `0ad1dfff` | 21:49:31Z, 21:49:38Z |
| Relecture du conseiller : sous-dossiers mesurés (C14), test concurrent du lot A avec témoin, `-race` | `50587e6d` | 21:53:45Z |
| Cas des licences mesuré dans `TestArtifactsShared` ; suite Go relancée à la main (16 paquets, `-race` sur `closure`, 21:55:42Z) | le commit qui suit | |

## Ce qui change

- **Lot A, tous types** : la ligne de `closure.json` d'un fichier est faite sous le verrou par le premier écrivain. Chaque
  écrivain de même contenu y ajoute ses PURL, et l'adresse et la preuve gardées sont la plus petite paire dans l'ordre des
  octets. Avant, un PURL pouvait se perdre (2 passages sur 8 pour `meme-contenu`), et l'adresse gardée était celle du premier
  arrivé.
- **Lot B, `artifacts.lock.yaml`** : des artefacts différents (tous les champs lus comparés) qui mènent au même chemin de
  `deps/` (`files/<nom>`, ou `maven/<groupe>/<artefact>/<version>/<fichier>`) sont tous refusés avant tout téléchargement, avec
  la raison « path shared by different artifacts of artifacts.lock.yaml: <chemin> ». Rien n'est écrit sur ce chemin. Le vrai
  doublon reste écrit une fois. Le contrôle a lieu au fetch : `closure read` ne change pas.

## Verdicts

| N° | Verdict | Source |
|---|---|---|
| K1 | **Tenue.** `doublon-url` : code 2, deux refus « path shared by different artifacts of artifacts.lock.yaml: files/x.bin », `deps/` vide, `bom.json` `5d9e07890478` ; 8 sorties identiques sur 8 après code, 4 sur 4 au rejeu | [c13-apres-1](resultats/c13-apres-1.txt), rejeu 20 |
| K2 | **Tenue.** `meme-contenu` : même chose, `bom.json` `3d64f49b5c36` ; 8 sur 8, puis 4 sur 4 | idem |
| K3 | **Tenue.** `doublon` : les 8 lignes de sortie sont identiques octet pour octet à celles d'avant code (`cmp`), `bom.json` `5787e7d9386a` | idem |
| K4 | **Tenue.** `TestWriteOrder` : avec le même contenu, la même ligne dans les deux ordres (plus petite adresse, union des PURL) ; un écrivain arrivé dans la fenêtre garde ses PURL ; un second contenu est refusé « two contents ». `TestWriteConcurrent` (ajouté après le rejeu, binaire inchangé `c9ff72b7`) : 8 écrivains à la fois, 300 fois : 0 PURL perdu, toujours la plus petite adresse. **Témoin** : le même test sur l'arbre de `39efd5a8` échoue, 299 passages sur 300 perdent un PURL et 290 gardent une autre adresse. `go test -race` (gcc, `CGO_ENABLED=1`) passe sur le paquet `closure` | `go test` |
| K5 | **Tenue.** `TestArtifactsShared` : deux contenus, un contenu à deux adresses, maven du même GAV à deux dépôts. Dans les deux ordres du verrou, les deux entrées sont refusées, rien n'est écrit, et `closure.json` et `bom.json` sont identiques. Le vrai doublon est écrit. **Témoin** : contrôle désactivé, le test échoue sur les trois cas (« two contents », fichier écrit, sorties différentes selon l'ordre) | `go test` |
| K6 | **Tenue.** `generic_sbom.sh` : seule la ligne closure de `doublon-url` change (0 fichier, 2 refus) ; la façade (code 5) et Hermeto (code 14) ne changent pas. `generic_etendu.sh` est inchangé | rejeu 20 |
| K7 | **Tenue.** 16 paquets de tests Go ; pièce R à 43 sur 43 ; 432 valeurs sur 432 ; lecteurs à 251/0/1/0 et 13 980/0/19/15 ; SPDX 45 sans faute et CycloneDX 45 valides | rejeu 20 |
| K8 | **Tenue.** Rejeu final 20 sur `02368758`, de 21:22:16Z à 21:48:22Z, binaire `c9ff72b7`, **aucun KO** ([resultats/rejeu-final-20.log](resultats/rejeu-final-20.log)). Différences avec le rejeu 19 (heures, dossiers et empreintes neutralisés), sans neutraliser `doublon-url` : voir la liste sous le tableau | rejeu 20 |

Différences avec le rejeu 19 :
- le commit, et les deux « source : commit » de `konflux_e2e.sh` ;
- le nom du dossier temporaire dans le message de Hermeto pour `npm-hors` ;
- les lignes de `pipfile_formes.sh` et de `local_dev.py` absentes du rejeu 19 (incident de `mise`), égales à son complément ;
- le message pnpm de Hermeto, qui nomme `prodlib` (rejeu 18 : `prodlib`, rejeu 19 : `devlib`) ;
- la ligne closure de `doublon-url` (K1) ;
- la nouvelle section du banc C13.

Les arêtes rpm restent à 217 ensembles sur 222 (5 écarts, comme au rejeu 19).

**Après le rejeu 20**, seuls des tests, le README, les documents et un banc hors rejeu (`c13_sous_dossiers.sh`) ont changé.
Le binaire reconstruit reste `c9ff72b7` (vérifié deux fois), donc il n'y a pas de rejeu 21 : c'est soumis au propriétaire.

## Constat C14 : sous-dossiers aplatis en natif

Mesuré après la relecture du conseiller ([c13-sous-dossiers-avant](resultats/c13-sous-dossiers-avant.txt) avec le binaire
`6693617d` reconstruit depuis `39efd5a8`, [c13-sous-dossiers-1](resultats/c13-sous-dossiers-1.txt) avec `c9ff72b7`), banc
`banc/c13_sous_dossiers.sh` : deux artefacts de `filename` `a/x.bin` et `b/x.bin`.

| Cas | closure natif avant | closure natif après | façade avant | façade après | Hermeto 0.64.0 |
|---|---|---|---|---|---|
| deux contenus | code 2, un fichier gardé, « two contents » | code 2, les deux refusés « path shared » | code 5 (« two contents ») | code 5 (« path shared ») | code 0, `deps/generic/a/x.bin` et `b/x.bin` |
| même contenu (deux hôtes) | code 0, un fichier, deux PURL | code 2, les deux refusés | code 5, « not found in closure.json: a/x.bin » | code 5 (« path shared ») | code 0, les deux fichiers |

- Le lecteur garde le nom final (`FinalName`) et le rangement natif écrit `files/<nom final>` : deux `filename` différents
  mènent au même chemin. Hermeto garde les sous-dossiers.
- **La façade refusait déjà ces deux verrous**, valides pour Hermeto. Ce n'est pas un effet de C13.
- **Effet de C13** : le même contenu sous deux sous-dossiers, admis en natif avant (code 0), est maintenant refusé. La
  décision du propriétaire visait « même filename » ; ici les `filename` diffèrent. C'est à trancher par lui.
- Le refus « not found in closure.json » de la façade (nom non relié), jamais exercé jusqu'ici, l'a été par le binaire
  d'avant ; avec `c9ff72b7` ce cas est refusé plus tôt.
- Garder les sous-dossiers en natif changerait le rangement de `deps/` et l'écart avec l'oracle : ce serait un autre chapitre.

## Choix de session, à valider par le propriétaire

- **Adresse et preuve gardées** pour un fichier écrit plusieurs fois avec le même contenu : la plus petite paire dans l'ordre
  des octets (lot A), et non l'ordre du verrou, que `Write` ne connaît pas.
- **« Même artefact »** : tous les champs de l'entrée lue sont égaux (adresse, empreintes, nom, champs déclarés,
  qualificatifs). Deux lignes qui ne diffèrent que par `license` (mesuré, `TestArtifactsShared`) : la lecture les fusionne
  en une entrée (même PURL), qui est refusée, et rien n'est écrit. Avant C13, cette entrée fusionnée était écrite.
- **Portée du lot B** : les chemins écrits par `generic()` sans `Props` et par `maven()`. Une entrée d'un autre verrou sur le
  même chemin est refusée aussi.

## Constats

- **L'oracle reste instable** sur ces cas, par construction. Sur `doublon-url` : 2 sorties sur 8 avant, 2 sur 8 après (3 contre 5),
  1 sur 4 au rejeu. Sur `meme-contenu` : 2 sorties à chaque mesure. Ce cas n'a pas de référence à égaler, et l'écart avec
  l'oracle est voulu. Aucun banc avec oracle ne le contient (pièce R et lecteurs inchangés).
- **Hermeto 0.64.0** : sur le banc pnpm, son message d'échec nomme `prodlib` (rejeu 18), `devlib` (rejeu 19), puis `prodlib`
  (rejeu 20). Cause non établie. Ce n'est pas un défaut de closure.
- **Lignes de l'oracle du banc C13** : elles varient d'un rejeu à l'autre par construction ; elles ne se comparent pas entre
  rejeux. Seules les lignes de closure doivent rester stables.
- **C13 est levé pour `artifacts.lock.yaml`** ([verdicts-generic.md](verdicts-generic.md), constats).

## Limites

- **Hors `artifacts.lock.yaml`**, deux contenus pour un même chemin restent tranchés par l'ordre d'arrivée (refus « two
  contents » du second). Les dix appels de `Write` sont listés au cadrage (lot C). Aucun cas n'est connu dans les corpus. Sur
  les 230 `closure.json` du rejeu 20, les refus « two contents » ou « path shared » ne viennent que des cas `doublon-url` et
  `meme-contenu` des bancs. Une adresse perdue, elle, ne se voit pas dans la sortie.
- **La course du lot A** est jugée par deux tests (fenêtre reproduite, 8 écrivains concurrents) et par `-race` ; le
  rejeu final ne l'exerce pas.
- **Un `maven` de maven-lockfile** (adresse complète, écrit par `maven()`) qui écrirait le même chemin qu'un artefact différent
  de `artifacts.lock.yaml` est refusé aussi. C'est voulu (chemin ambigu) mais non mesuré. Gradle écrit par `writeGradle`, qui ne
  consulte pas ce contrôle.
- **Le PURL déclaré** : deux artefacts `closure-1.0` de noms différents peuvent déclarer le même PURL ; ils restent deux
  composants distincts (`TestGenericDeclaredTwice`, inchangé).

## Erreurs de ma part pendant le chapitre

- **Relevé égaré** : la sortie du premier banc a été écrite par `tee ../../../../scratch-c13.txt` hors du worktree
  (`.claude/worktrees/`), puis déplacée dans `resultats/` avant le commit.
- **Premier test K5 faux** : il comparait deux projets de noms différents (`t.TempDir()`), d'où un faux « dépend de l'ordre ».
  Corrigé avec un même nom de projet avant le commit.
- **Cas des licences annoncé sans mesure** (« refusées » au pluriel) : mesuré ensuite, la lecture fusionne les deux lignes en une
  entrée, refusée. Corrigé dans `fc30fbf8`.
- **Heure de validation inventée** (21:56:45Z) dans l'ADR et les verdicts : remplacée par le relevé `date -u` (22:01:26Z) ;
  l'ADR a été corrigé dans un second commit (`a88b16bc`).

## Validation du propriétaire

Réponses relevées à 22:01:26Z (`date -u` lancé juste après la réponse) :
- « Je valide les trois (Recommandé) » : la plus petite adresse gardée pour un même contenu, « même artefact » au sens de tous
  les champs lus, et le contrôle étendu aux maven de maven-lockfile sont validés. L'absence de rejeu 21 est acceptée.
- « Chapitre à part (Recommandé) » pour C14 : C13 reste tel quel. Un chapitre à part gardera plus tard les sous-dossiers en
  natif ; il n'est pas ouvert.
