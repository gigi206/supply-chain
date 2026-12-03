# Brique 13b, J1 : prédictions (écrites avant le passage)

Accord : « Lance J1 (Recommandé) », réponse du propriétaire à 2026-12-03T18:15:16Z, sur la question « Je lance J1 de la 13b, le relevé à distance en lecture seule (santé d'ORT et de ScanCode toolkit, forme de leurs releases, fonctionnement hors réseau) ? ». Prédictions écrites avant l'accord (commit `5951f1db`), inchangées. J1 sort vers deux hôtes : `api.securityscorecards.dev` et `api.github.com`. Rien ne sera installé ni exécuté depuis l'extérieur : seuls des textes de réponse d'API seront lus.

Script : [`j1-releve.sh`](../j1-releve.sh), écrit après l'accord, sur le modèle de celui de la 11 (étapes `ort` et `scancode`), et commité avant le passage. `gh` sera lancé sans `GITHUB_TOKEN`, et curl sans `-L`. *Correctif du 03/12/2026, après le passage : `gh` a servi les identifiants enregistrés dans le trousseau (`gh auth status` : connecté). L'option de la question disait « gh sans jeton » : c'était inexact. Le relevé de la 11 employait la même fonction `gh` ; son cas n'a pas été relu à 13:24Z.* Les réponses brutes resteront sous `~/.cache` (hors git). Les journaux ne contiendront aucun identifiant de personne : les auteurs et les fusionneurs seront comptés, pas nommés.

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | ORT (`oss-review-toolkit/ort`) a publié une release dans les 30 derniers jours (le doc 00 note des majeures chaque semaine) | haute | `j1-ort.log` |
| P2 | L'API Scorecard rend un score pour ORT, au moins 6 (6,3 au 28/10) | moyenne | `j1-ort.log` |
| P3 | ORT n'a toujours pas de SECURITY.md | moyenne | `j1-ort.log` |
| P4 | La dernière release d'ORT ne porte aucune pièce de signature ni de provenance (`.sig`, `.pem`, `.intoto.jsonl`, bundle) | basse | `j1-ort.log` |
| P5 | L'API Scorecard rend « n/d » pour ScanCode toolkit (`aboutcode-org/scancode-toolkit`), comme au 28/10 (doc 00, ligne 378) | moyenne | `j1-scancode.log` |
| P6 | **La dernière release stable de ScanCode toolkit a plus de 6 mois.** Le doc 00 la date de 01/2026, avec une v33 en RC. Le critère « release ≤ 6 mois » du doc 04 (§1) ne serait plus tenu par une release stable, ce qui suffit à « À surveiller », son verdict actuel. La règle « Risqué » du doc 04 est « aucune release depuis plus de 12 mois » : si P6 tient sans release depuis 01/2026, ScanCode s'en approche. Qu'une RC compte comme release n'est écrit nulle part | moyenne | `j1-scancode.log` |
| P7 | La release de ScanCode toolkit publie des archives pour Linux, une par version de Python, avec un fichier de sommes | basse | `j1-scancode.log` |
| P8 | ORT, à sa dernière étiquette, demande Java 21 ou plus | basse | `j1-ort.log` |
| P9 | La documentation d'ORT, à cette étiquette, décrit un analyzer qui appelle les gestionnaires de paquets, et un fournisseur de curations ClearlyDefined actif par défaut, qu'on peut désactiver | basse | `j1-ort.log` |

**P6 compte le plus.** *Lecture de la session* : si elle tient, la date exacte de la dernière release, stable ou RC, dit combien de temps ScanCode reste hors de la règle « Risqué » du doc 04, qui l'interdirait. Le verdict reste une décision du propriétaire, comme pour ko à la 11.

## Résultats (passage du 03/12/2026, 18:16:13Z à 18:16:47Z, complément `ortref` à 18:17:09Z)

Journaux : [`j1-ort.log`](j1-ort.log), [`j1-scancode.log`](j1-scancode.log), [`j1-ortref.log`](j1-ortref.log). D'un trait, sans reprise. Le complément `ortref` est un écart annoncé ici : même hôte, même objet, ajouté au script après le passage parce que `extraits` ne montrait que 6 des 17 lignes de `reference.yml`.

| # | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue** | ORT 100.0.0 du 03/12/2026 ; 65 releases en un an, aucune préversion |
| P2 | **Tenue** | Scorecard 6,3 (relevé du 03/12 ; Maintained 10, Signed-Releases 8, Code-Review 10, Vulnerabilities 0) |
| P3 | **Tenue** | SECURITY.md absent à la racine, sous `.github/` et sous `docs/` ; 1 avis publié en un an |
| P4 | **Fausse** | 8 pièces, dont 4 signatures `.asc` (archives `ort` et `orth`, `.tgz` et `.zip`) ; aucun fichier de sommes. La clé des `.asc` n'est ni lue ni vérifiée |
| P5 | **Tenue** | Scorecard « n/d » pour ScanCode toolkit |
| P6 | **Fausse** | **ScanCode toolkit v33.0.0, release stable du 01/12/2026.** Quatre des cinq dernières releases du dépôt sont celles de `commoncode` (dernière du 29/10). Relu dans le cache local, sans réseau : stable précédente v32.5.0 du 15/01/2026, préversion v33.0.0rc1 du 19/05/2026. Le critère « release ≤ 6 mois » est tenu depuis le 01/12 ; il ne l'était plus par une release stable de mi-juillet au 30/11 |
| P7 | **Fausse en partie** | Archives Linux par version de Python (3.10 à 3.14), plus roues et sources : 25 pièces. **Aucun fichier de sommes, aucune signature** |
| P8 | **Tenue pour la construction** | `gradle.properties` à 100.0.0 : `javaLanguageVersion = 25` (JDK de construction) ; le Dockerfile part de `eclipse-temurin:$JAVA_VERSION-jdk`. Le Java demandé à l'exécution n'est pas lu |
| P9 | **En partie** | Analyzer : « Analysis works by querying the detected package managers » (`analyzer.md`, ligne 9). ClearlyDefined figure dans `reference.yml` (ligne 97) comme fournisseur de curations, et en lecteur de résultats de scan (ligne 366). Le fournisseur `OrtConfig` y est activé par `enabled: '${USE_ORT_CONFIG_CURATIONS:-true}'` (lignes 95 et 96). Le scanner « will automatically download the sources of the dependencies via the *downloader* » (`scanner.md`). **« Actif par défaut » n'est établi pour aucun d'eux** : ce fichier est une configuration de référence, avec des valeurs d'exemple (`secret`, `localhost`) |

**Santé, comptée (aucun nom)** :

- ORT : 744 commits en 90 jours, 15 comptes humains, le plus actif à 46 % ; 4 comptes de fusion sur les 100 dernières PR, le premier à 51.
- ScanCode toolkit : 62 commits en 90 jours, 7 comptes humains, le plus actif à 65 % ; 5 comptes de fusion, le premier à 78 sur 100 ; aucun avis publié ; licence du dépôt `NOASSERTION` pour l'API GitHub ; Python ≥ 3.10.
- Employeurs : non établis, pour les deux.

**Limites du relevé** : l'arbre de ScanCode à v33.0.0 est tronqué par l'API (60 653 fichiers listés) ; les pages d'installation ont été trouvées, mais la liste peut être incomplète. « SECURITY.md absent » vaut pour les trois chemins lus dans chaque dépôt, pas pour un dépôt `.github` de l'organisation, non lu. Les réponses brutes (`~/.cache/supply-chain-poc/13b/j1`, hors git) sont effacées après ces relectures.

**Ce que J1 ne ferme pas** : aucun des 8 points du cadrage. *Lecture de la session* : les verdicts du doc 04 tiennent tels quels (ORT « Sain » sans SECURITY.md ; ScanCode « À surveiller », sans signature ni SECURITY.md, release récente). Les changer serait une décision du propriétaire.
