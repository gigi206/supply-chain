# Chapitre generic : verdicts

Mesures du 2026-12-05 (`date -u`). Cadrage, additifs et prédictions : [cadrage-generic.md](cadrage-generic.md).

| Étape | Commit | Heure |
|---|---|---|
| Cadrage avant tout code | `12a72a65` | 19:56:50Z |
| Retouche avant présentation | `c43a55c7` | 20:01:50Z |
| Choix (c) `closure-1.0` (20:07:11Z), règle et prédictions H1 à H9 | `b2d3813f` | 20:09:35Z |
| Code des volets 1 et 2, tests, bancs | `e2d6a158` | 20:16:18Z |
| Décisions du volet 3 et des champs hors `closure-1.0` (20:24:20Z), prédictions G3, G5, I1, I2 ; corrections du conseiller | `bcef7068` | 20:24:52Z |
| Code du volet 3 et des champs hors `closure-1.0`, catégorie du banc des lecteurs | `39efd5a8` | 20:27:01Z |

**Binaires** :
- `c45335bd` : volets 1 et 2, construit depuis l'arbre de `e2d6a158`.
- `6693617d` : tout le chapitre, construit depuis l'arbre de `39efd5a8` (le code Go ne change plus ensuite).
- Référence d'avant : `40121c65`, gardé hors du dossier du rejeu 18, effacé ensuite.

## Ce qui change

1. **Façade** :
   - chaque artefact du verrou generic, maven compris, est relié sous `deps/generic/<nom>`. Le nom est celui de Hermeto : le
     `filename` du verrou, sous-chemin gardé, ou le dernier nom de l'adresse ;
   - un nom vide, absolu, avec `..` ou donné deux fois est refusé avant tout téléchargement, de même qu'une adresse donnée deux
     fois ;
   - un nom non relié refuse le run.
2. **Format `closure-1.0`** :
   - modèle strict : toute clé est contrôlée, `auth` n'est pas admis ;
   - champs `purl` (avec version), `cpe` (CPE 2.3), `license` (expression SPDX) et `scope` (`dev`, `build`) ;
   - le composant prend le PURL, le nom, la version et le CPE déclarés, avec `supply-chain:declared-identity=true`.
3. **Classifier maven** : dans le PURL (`?classifier=sources`), toutes versions.
4. **Volet 3** : `artifacts` absente, nulle ou qui n'est pas une liste est refusée, dans toutes les versions.
5. **Champs étendus hors `closure-1.0`** : refusés, avec un message qui nomme `closure-1.0`.
6. **Liste SPDX** : déplacée de `sbom` dans `spdxlic`, pour que le lecteur la lise sans cycle d'import.

## Verdicts

| N° | Verdict | Mesure |
|---|---|---|
| G1 | **Tenue.** `generic_e2e_maven` par konflux-build-cli : prefetch code 0. Dans le conteneur sans réseau, `deps/generic/` porte `ant.jar` et `ant-launcher.jar` avec les sommes du verrou. `generic_e2e` est inchangé. **Témoin** (binaire `40121c65`) : `cd: can't cd to /cachi2/output/deps/generic`, noms absents | [resultats/generic-konflux-1.txt](resultats/generic-konflux-1.txt), [resultats/generic-konflux-temoin.txt](resultats/generic-konflux-temoin.txt), 20:14:18Z à 20:14:19Z |
| G2 | **Tenue.** Façade :<br>- `maven`, `classifier` et `sources` portent `deps/generic/ant.jar`, `ant-launcher.jar` et `ant-sources.jar` ;<br>- `sous-dossier` porte `deps/generic/outils/is-number.tgz` ;<br>- `doublon` et `maven-hors` rendent le code 5 ; `doublon-url` aussi, maintenant refusé avant tout téléchargement.<br>Ce sont les rangements de Hermeto | [resultats/generic-sbom-1.txt](resultats/generic-sbom-1.txt) (`c45335bd`), [resultats/generic-sbom-2.txt](resultats/generic-sbom-2.txt) (`6693617d`) |
| G3 | **Tenue.** `faute` : closure code 1, façade code 5, « missing or unreadable artifacts list ». `champ` reste lu | generic-sbom-2 |
| G4 | **Tenue, hors `doublon-url`.** `bom.json` natifs identiques à la référence (`cmp`) pour `e2e`, `maven`, `v2-nom`, `champ`, `sous-dossier`, `doublon` et `maven-hors`. `classifier` et `sources` changent comme H7 l'annonce. `doublon-url` : voir C13 | generic-sbom-1 et 2 |
| G5 | **Tenue.** Banc des lecteurs, binaire `6693617d`, de 20:26:00Z à 20:27:39Z :<br>- sans altération : 251 cas, 0 écart, 1 écart voulu dev local, 0 « artifacts absente » ;<br>- avec altérations : 13 980 cas, 0 écart, 19 dev local, **exactement 15** « artifacts absente ».<br>Les messages de refus différents passent de 1 168 à 1 171. Les 3 nouveaux sont des altérations generic où `artifacts` n'est pas une liste : les deux côtés refusent, closure plus tôt (« missing or unreadable artifacts list » contre « artifact: dictionary expected ») | journaux du banc hors git, total relevé ici |
| G6 | **Tenue.** Tests `TestGenericNames` (noms, défaut maven, sous-chemin ; refus du nom vide, absolu, avec `..`, en double, d'une adresse en double), `TestGenericArtifactsRequired`, `TestGenericExtended`, `TestGenericDeclaredTwice`. Les 16 paquets de tests Go passent | `go test ./...` |
| H1 | **Tenue.** Banc des lecteurs, binaire `c45335bd` : mêmes comptes qu'au rejeu 18 (251/0/1, 13 980/0/19) | 20:18:54Z à 20:20:31Z |
| H2 | **Tenue.** Chaque verrou fautif est refusé par `closure read` ; le même verrou en 1.0 sans le champ est lu | [resultats/generic-etendu-2.txt](resultats/generic-etendu-2.txt), 20:26:48Z à 20:26:55Z |
| H3 | **Tenue.** lodash : `library`, nom `lodash`, version `4.17.20`, PURL `pkg:npm/lodash@4.17.20`, SHA-256, `supply-chain:declared-identity=true`, licence `MIT` (CycloneDX et `licenseDeclared` SPDX) | generic-etendu-2 |
| H4 | **Tenue.** zlib : nom `zlib`, version `1.2.11`, `cpe` `cpe:2.3:a:zlib:zlib:1.2.11:*:*:*:*:*:*:*`, référence SPDX `SECURITY`/`cpe23Type`, licence `Zlib`, portée `excluded`, `supply-chain:build` | generic-etendu-2 |
| H5 | **Tenue pour la forme, bornée à cinq champs** (type, nom, version, PURL, CPE ; gabarits de `poc/benchmarks/fermetures/scanner-cve.sh`, passage 2) :<br>- lodash égale **L2** sur les cinq (`library`, `lodash`, `4.17.20`, `pkg:npm/lodash@4.17.20`, sans CPE) ;<br>- zlib égale **G3L** sur le type, le nom, la version et le CPE ; son PURL `pkg:generic/zlib@1.2.11` n'a pas les qualificatifs `checksum` et `download_url` du gabarit.<br>La portée `excluded`, la licence et les propriétés n'étaient dans aucun cas du 27/11 : leur effet sur Grype n'est pas mesuré. SPDX : « 1 documents sans faute sur 1 » ; CycloneDX 1.6 : « BOM validated successfully ». La remontée des avis n'est pas mesurée (base de Grype absente du poste). *Correction du 2026-12-05* : l'additif du cadrage citait `L1` pour lodash ; le cas npm typé du 27/11 est `L2` | generic-etendu-2 |
| H6 | **Tenue.** Façade code 0, `deps/generic/lodash-4.17.20.tgz` et `v1.2.11.tar.gz`, même identité. Hermeto 0.64.0 : code 14 | generic-etendu-2 |
| H7 | **Tenue.** `sources` : `pkg:maven/org.apache.ant/ant@1.10.14?classifier=sources`. `classifier` : le jar principal garde `pkg:maven/org.apache.ant/ant@1.10.14` et `file_name=` disparaît | `diff` des `bom.json`, generic-sbom-1 |
| H8 | **Tenue.** Les tests de `sbom` passent sans retouche, `spdxLicenseIDs` restant un alias | `go test ./...` |
| I1 | **Tenue.** En 1.0, `purl` (par adresse et maven), `cpe`, `license` et `scope` sont refusés avec « is read only in a closure-1.0 lockfile » ; `flavour` et `auth` restent lus (ignorés) | generic-etendu-2 |
| I2 | **Tenue.** Aucun ÉCART au banc des lecteurs (G5) | G5 |
| G7/H9 | **Tenue, avec un complément.** Rejeu final 19 sur `39efd5a8`, de 20:28:07Z à 20:56:40Z, binaire `6693617d` ([resultats/rejeu-final-19.log](resultats/rejeu-final-19.log)) :<br>- **aucun KO** ; pièce R à 43 sur 43 ; 432 valeurs égales sur 432 ; 16 paquets de tests Go ;<br>- SPDX 45 sans faute, CycloneDX 45 valides.<br>**Incident** : `mise` a été mis à jour par Homebrew (2026.12.3) à 20:54:13Z, pendant le rejeu, sans que la session l'ait lancé. Le shim `python3` a manqué à 20:54:12Z : `pipfile_formes.sh` s'est arrêté après `git-sans-ref`, et `local_dev.py` n'a pas tourné. Ces deux bancs ont été rejoués seuls, avec le même binaire sur le même commit, de 20:57:27Z à 20:57:37Z ([resultats/rejeu-final-19-complement.log](resultats/rejeu-final-19-complement.log)) : sortie identique au rejeu 18, sans KO. Les autres étapes ont tourné avant ou après cette seconde.<br>**Comparé au rejeu 18** (heures, dossiers, empreintes neutralisés), seules diffèrent :<br>- le commit et les deux « source : commit » de `konflux_e2e.sh` ;<br>- une durée de yarn ;<br>- les deux lignes « total » des lecteurs (G5) ;<br>- la section `generic_e2e_maven` de `konflux_generic.sh` (G1) ;<br>- le message d'échec de Hermeto sur pnpm, qui nomme `devlib` au lieu de `prodlib` (ordre de Hermeto) ;<br>- les lignes des deux nouveaux bancs, égales aux sorties d'avant, aux chemins près et au cas `doublon-url` près (C13). | rejeu 19 et complément |

**Même PURL déclaré par deux fichiers** : deux composants, `pkg:generic/x@1.0?file_name=lodash-4.17.20.tgz` et
`…?file_name=v1.2.11.tar.gz`, et la façade relie les deux fichiers (generic-etendu-2).

## Constats hors chapitre

- **C13, `doublon-url`** : deux archives par adresse de même `filename` gardent un seul fichier (refus « two contents for
  files/x.bin »). Lequel est gardé change d'un passage à l'autre : six passages par binaire, avec `40121c65` comme avec
  `c45335bd`. La sortie native n'est donc pas reproductible dans ce cas. C'est un comportement antérieur au chapitre ; la façade
  refuse maintenant ce verrou avant tout téléchargement.
  *Note du 2026-12-05 :* traité au chapitre C13 ([verdicts-c13.md](verdicts-c13.md)). closure refuse maintenant les deux
  artefacts avant téléchargement, et la sortie est stable.
- **Annotation de la façade** : un PURL déclaré `pkg:npm/…` donne `hermeto:backend:npm`. Un `pkg:rpm` déclaré serait traité comme
  rpm pour les arêtes seulement (`isRPM`, lu) ; un artefact generic n'en a pas.
- **C2, C6, C8** (annotation `x-maven` des artefacts maven, clé `lockfile`, `auth`) : inchangés, hors chapitre.
  *Note du 2026-12-06 :* C2 et C6 traités au chapitre C6 + C2 ([verdicts-c6-c2.md](verdicts-c6-c2.md)) ; C8 reste ouvert.

## Choix de session, validés par le propriétaire

*Validation du 2026-12-05 (relevée à 21:01:48Z)* : « Je valide les cinq (Recommandé) » pour les cinq premiers points, et
« Accepter le complément (Recommandé) » pour le rejeu 19. Le complément vaut donc rejeu final, et c'est noté comme écart à la
règle du rejeu complet.

- **Champ `version` retiré** du format `closure-1.0`, alors que la question posée le nommait : la version vient du PURL, qui
  l'exige.
- **`auth` refusé en `closure-1.0`**, puisque closure ne l'applique pas (C8).
- **`purl` refusé sur un artefact maven** : son identité vient des coordonnées.
- **Portée limitée à `dev` et `build`.**
- **Façade** : une adresse en double et un nom non relié refusent le run. Le refus du nom non relié n'a jamais été déclenché par
  un banc ; le rejeu montre seulement que le mandataire de registre passe encore (X4).
- **Rejeu 19 avec complément** plutôt qu'un rejeu 20 complet (voir G7/H9).

## Écarts

- **Avec l'oracle**, deux écarts voulus comptés à part : dev local (chapitre précédent) et « artifacts absente » (15 en
  altérations). Le classifier et les champs hors `closure-1.0` n'en ajoutent aucun sur le corpus et les altérations.
- **Avec Hermeto 0.64.0** : la façade range comme lui. Hermeto refuse `closure-1.0`, donc pas de repli pour un verrou étendu.
  closure écrit le type `library`, Hermeto `file`.

## Erreurs de ma part pendant le chapitre

- **Mauvaise lecture du code** : je pensais que deux jars de même GAV fusionneraient. Ils étaient distingués par `file_name=`.
- **Première borne fausse** : `unreadable` n'était pas traité dans `alterations_generic.py`. Corrigé avant le cadrage.
- **Commit attribué au mauvais binaire** dans le cadrage : corrigé par une note datée.
- **`curl` sans `-L`** dans le premier passage de `generic_etendu.sh` : il a relevé l'empreinte d'une page vide, et closure a
  refusé à raison. Avant cela, `zlib.net` avait été choisi alors qu'il n'est pas dans la liste des hôtes relus ; c'est l'archive
  du tag GitHub qui est prise.
- **Téléchargement hors banc** du jar `sources` d'ant, sans accord : signalé au cadrage.
- **Attentes de test mal écrites** au premier passage de `TestGenericExtended` (deux) et de `TestGenericArtifactsRequired` (une) :
  les refus avaient lieu, avec un autre message.

## Limites

- **H5** juge la forme, pas la remontée des avis par Grype.
- **Hermeto refuse `closure-1.0`** : un verrou étendu n'a pas de repli Hermeto. Aucune tâche ne passe `generic` aujourd'hui
  (C9).
- **Fusion de la 07a** : elle perd les CPE, donc un CPE déclaré y serait perdu (mesure du 27/11).
- **Nom non relié dans la façade** : le refus n'est exercé que par lecture du code. *Note du 2026-12-05 :* il a été déclenché par le binaire `6693617d` sur deux
  `filename` de même nom final (`a/x.bin`, `b/x.bin`, même contenu), voir C14 dans [verdicts-c13.md](verdicts-c13.md) ; depuis le chapitre C14 ([verdicts-c14.md](verdicts-c14.md)), ces deux `filename` sont rangés à part et admis. Le cas du mandataire de registre est couvert
  par `konflux_mandataire.sh` du rejeu (X4, generic).
