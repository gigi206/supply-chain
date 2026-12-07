# gomod téléchargé par le vrai go : verdicts du rejeu 25

Le cadrage, les décisions et les mesures sont dans [cadrage-gomod-binaire.md](cadrage-gomod-binaire.md).

Le rejeu complet a tourné du 2026-12-07T08:41:56Z au 09:14:58Z, sur le commit `654365a4`, avec le binaire `f1ca7337…` et go
1.27.3. Il sort avec le code 0. Son journal est archivé dans [rejeu-final-25.log](resultats/rejeu-final-25.log).

Le journal a été comparé ligne à ligne à celui du rejeu 24 ([rejeu-final-24.log](resultats/rejeu-final-24.log)), une fois
neutralisés les dates, les dossiers datés, les commits et les durées.

## Verdicts des prédictions du rejeu

| N° | Mesure | Verdict |
|---|---|---|
| GM9 | e2e hors réseau : `99ddc97c…`, `4edbd0c5…`, `aced5612…`, les sha256 du rejeu 24. Même chose par konflux_e2e en SPDX et en CycloneDX, avec mobster à 0 ligne error/warning | **tenue** |
| GM10 | Lecteurs : 251 cas puis 13 980 cas altérés, 0 écart, comme au rejeu 24 | **tenue** |
| GM30 | Fermetures : 43 cas égaux sur 43. go-oras et go-yq sont égaux à Hermeto en noms et en octets (27 `.zip`, 32 `.mod`, 27 `.info` ; 33, 43 et 33), code 0, sans refus. Les autres cas sont égaux à l'oracle, vendor/ggcr et vendor/chains compris | **tenue** |
| GM31 | `temoins.py` : tous tenus (attendus de B4). `temoins_suite.py` : 7 tenus sur 7 | **tenue** |
| GM32 | `gomod_temoins.sh` : 9 OK sur 9, soit 8 refus et un passage sain sans fils de télémétrie ; sources intactes | **tenue** |
| GM33 | Mandataire gomod en mesure sous `unshare -rn` : code 0 ; X2 109 réponses 200 ; X1 « 109 fichiers sous deps/ », 33 composants marqués, sortie identique hors marque ; X4/X8 : 109 fichiers, identiques hors marque. Z3 de la capture : 0 marque différente | **tenue** |
| GM34 | Arêtes : go-oras 59 et go-yq 70, référence seule 0 et outil seul 0. « arêtes égales aux gestionnaires » passe de 13 à **15** | **tenue** |
| GM35 | SPDX : 68 documents sans faute sur 68. CycloneDX 1.6 : 90 valides sur 90 (mêmes comptes qu'au rejeu 24) | **tenue** |

**Lignes changées hors prédiction**, toutes expliquées :
- **e2e sample-app** : « 3 files, 218905 bytes » devient « 4 files, 219091 bytes ». C'est le `.info` de chi v5.2.3 (186 octets),
  qui entre par la voie médiane. La ligne n'était pas prédite.
- **Journal** : une ligne « gomod: go mod download by … (go version go1.27.3 …), GOPROXY=https://proxy.golang.org » sur la sortie
  d'erreur du `fetch` de l'e2e. Elle est voulue : on sait quel go a téléchargé.
- **Captures** : 5 094 fichiers contre 5 054 (B6). Les 89 réponses gomod passent à 109.
- **Bom de Konflux** : 34 composants au lieu de 42 pour go-yq, ce qui suit « go décide ».
- **Bruit déjà connu** :
  - C13 : la répartition des sorties **de l'oracle** sur 4 passages varie (2 puis 1, 1 puis 2), car l'oracle est non
    déterministe (cadrage C13). Les lignes de closure sont inchangées ;
  - local-dev-js : le paquet que Hermeto cite dans son erreur pnpm (prodlib, puis devlib), non déterministe chez Hermeto ;
  - noms temporaires de Hermeto, heures du journal, durée de yarn, coupe d'une ligne de W6.

## Choix de session à valider

1. **Binaire go** : le `go` du `PATH`, comme Hermeto. Un chemin dont le dernier lien ne s'appelle pas `go` (un shim) est refusé.
   Le chemin et `go version` sont écrits au journal. Le banc met go 1.27.3 de `outils:go-1.27` en tête du `PATH`.
2. **Refus** :
   - un module en cause (champ `Error` du flux `-json`, ou contrôle de closure) refuse par son PURL ;
   - un échec de go sans module (message sur la sortie d'erreur) refuse par le module principal du paquet ;
   - rien n'est écrit pour un paquet refusé, et ses modules ne sont pas cités comme « non téléchargés ».
3. **Porte d'avant go** : seules les entrées du registre à motif (« requis par un go.mod sans ligne d'archive ») empêchent de lancer
   go. Les refus restent ceux de l'oracle.
4. **Paquet vendorisé** : go télécharge, rien n'est écrit, et les archives contrôlées nourrissent la comparaison de `vendor/`.
   Un fichier sans ligne dans les sommes y est laissé de côté ; un fichier contredit fait refuser.
5. **Reprise** : jusqu'à 5 passages de `go mod download`, comme Hermeto, avec attentes de 1, 2, 4 et 8 s. La clé
   `download_max_tries` de la façade reste acceptée sans effet.
6. **Télémétrie** : fichier `mode` à `off` dans le `HOME` jetable. Sans lui, go lançait un fils détaché qui écrivait des compteurs.
   `GOTELEMETRY=off` est ignoré par go.
7. **Modules de `go.sum` non téléchargés par go** (8 pour go-oras, 8 pour go-yq) : ils sont cités au journal, pas dans
   `closure.json`, dont la forme ne change pas.
8. **Banc** :
   - go-oras et go-yq sont comparés à Hermeto, et plus à l'oracle ;
   - trois témoins gomod de `temoins.py` sont réorientés, puisque le cache n'est plus lu pour gomod ;
   - `gomod_temoins.sh` est ajouté au rejeu ;
   - les captures du vrai Nexus sont refaites, et les anciennes sont gardées hors git.

## Restes nommés, hors du chapitre

- **GM11** : les scénarios gomod du corpus de Hermeto par la façade ne sont pas mesurés. `gomod_workspaces` est refusé par closure
  avant go, comme avant le chapitre (somme manquante), là où Hermeto passe en consultant sum.golang.org.
- **Variables de transport** : `SSL_CERT_DIR`, `HTTPS_PROXY` et `NO_PROXY` ne sont pas transmises à go (N). Le client de closure
  honore `HTTPS_PROXY`.
- **`Origin` des `.info`** (dépôt et commit) pour le SBOM : nommé, pas tranché.
- **Q7** : une chaîne Go par ligne `go` dans l'image de prefetch.
- **`aretes_gestionnaires.py`** prend encore la 1.27.3 de `~/go/pkg/mod`, d'origine non vérifiée, alors que la tâche
  `outils:go-1.27` fournit une 1.27.3 vérifiée.
- **`README.md` de `fermeture/`** : section « gomod by the real go » ajoutée, passage du mandataire corrigé (gomod passe par `GOPROXY`).

## Après la relecture du conseiller : GM36, GM37, rejeu 26

- **GM36 tenue** : go suit une redirection du mandataire hors de son préfixe, et closure accepte, car le zip est contrôlé et vrai.
  La règle validée « redirection sous le préfixe » ne vaut donc pas pour gomod. C'est un écart nommé, qui s'ajoute aux choix à
  valider. Corrigé dans l'additif de l'ADR et le README : go suit aussi les redirections de proxy.golang.org vers
  `storage.googleapis.com`.
- **GM37** : un défaut a été trouvé. Un module sans dépendance faisait échouer tout le passage (code 1), parce que go n'écrit
  alors pas de `cache/download`. Corrigé, avec un test. La branche espace de travail a tourné
  (`gomod_e2e_1_22_workspace_vendoring` : 16 modules comparés, identiques), et le cas à plusieurs paquets aussi
  (`gomod_e2e_multiple_modules`, égal à Hermeto). `gomod_corpus.py` entre au rejeu.
- **Rejeu 26** (2026-12-07T09:20:00Z à 09:55:32Z, commit `aae3c741`, binaire `22fe8f30…`, code 0, journal
  [rejeu-final-26.log](resultats/rejeu-final-26.log)) : **GM38 tenue**.
  - Toutes les lignes du rejeu 25 se retrouvent, plus « corpus gomod de Hermeto : 19 scénarios ; 12 égaux à Hermeto ; codes
    11 × 0, 6 × 1, 2 × 2 ».
  - Les autres différences avec le rejeu 25 viennent de l'oracle de C13 (répartition des sorties sur 4 passages) et de Hermeto :
    dossier `deps/` partiel après son échec « fichier-dossier », déjà vu au rejeu 22.

**Conséquences à valider avec les choix de session** (en plus de la liste ci-dessus) :
- **Projets servis avant, refusés maintenant** : un `go.sum` ou un `go.work.sum` incomplet fait refuser tout le paquet, même s'il
  ne manque qu'une ligne `/go.mod`, que la porte d'avant go ne voit pas. Pour un paquet arrêté par la porte, plus rien d'autre
  n'est écrit, alors que l'oracle écrivait les autres modules.
- **Coût** : la copie de tout l'arbre des sources et le modcache vont sous la sortie, pendant le passage (environ 2,5 Go pour
  chains). Il faut le réseau (ou un mandataire) pour gomod, même avec `--cache`.
- **Reprise** : un refus déterministe (404, somme contredite, ligne `go` trop haute) attend 15 s, soit 4 attentes.
- **Redirections** : go suit celles du `GOPROXY`, y compris hors du préfixe d'un mandataire (GM36).

## Validation du propriétaire

Réponse « Je valide » à « Valides-tu les choix de session du chapitre gomod ? » (relevé `date -u` juste après la réponse :
2026-12-07T09:59:56Z). Les choix de session ci-dessus sont validés, avec leurs conséquences, l'écart des redirections (GM36)
compris. Le chapitre gomod par le vrai go est clos.

## Défaut trouvé après la validation : `go version` hors de l'environnement de go (GM39 à GM41, rejeu 27)

Constat, mesures D1 à D4 et prédictions dans [cadrage-gomod-binaire.md](cadrage-gomod-binaire.md), section « Défaut trouvé après
la validation ». Le défaut ne touchait pas le téléchargement, qui gardait l'environnement de la section 2. Il touchait le seul appel
à `go version`, qui sert à la ligne de journal :
- cet appel héritait du dossier courant et de l'environnement de l'appelant ;
- un `go.mod` à ligne `go` plus haute, ou un `GOTOOLCHAIN` de l'appelant, lui faisait chercher une autre chaîne ;
- il écrivait la télémétrie de go sous le `HOME` de l'appelant ;
- son erreur était jetée.

Le témoin du banc a, lui, laissé deux `go.sum` hors de ses dossiers, dont `banc/go.sum`, commité par erreur dans `93368e96` et
retiré.

**Correction** (`c9a832b2`) : `go version` tourne sous `goEnv`, avec le `HOME` jetable où le fichier `mode` est à `off`, depuis
`<sortie>/tmp-go/version`, effacé ensuite. Son erreur est écrite au journal. `gomod_temoins.sh` lance chaque cas depuis un dossier
courant vide qui doit le rester, et ajoute le témoin « appelant ».

| N° | Mesure | Verdict |
|---|---|---|
| GM39 | Binaire du rejeu 26 (`22fe8f30…`) : `go-sum-change` KO (un `go.sum` dans son dossier courant) ; « appelant » KO (version vide au journal, 15 entrées sous le `HOME` neuf : compteurs de télémétrie et verrou de go1.99.0) | **tenue**, avec un détail faux : aucun fils de télémétrie dans ce cas, les compteurs sont écrits sans lui |
| GM40 | Binaire corrigé `b5bbbb4a…` : 10 OK sur 10 ; `go test` passe, `TestGoVersion` compris | **tenue** |
| GM41 | Rejeu 27 (2026-12-07T10:20:47Z à 10:53:39Z, commit `c9a832b2`, binaire `b5bbbb4a…`, le même que celui de GM40, code 0, journal [rejeu-final-27.log](resultats/rejeu-final-27.log)) | **tenue** |

Détail de GM41 :
- Face au rejeu 26, la seule ligne changée hors bruit est « témoins gomod de closure : 10 OK, 0 KO » (9 OK avant).
- La ligne « gomod: go mod download by … (go version go1.27.3 linux/amd64) » de l'e2e est inchangée, de même que les sha256 de l'e2e
  et le corpus gomod (19 scénarios, 12 égaux).
- Le reste est le bruit déjà connu : commits des dépôts de banc, nom temporaire de Hermeto, heures, et répartition des sorties de
  l'oracle de C13.
- Aucun `go.sum` hors des dossiers du rejeu.

**Correction des textes** : « télémétrie coupée » (additif de clôture de l'ADR, état en vigueur, README) ne valait que pour le
téléchargement jusqu'à `c9a832b2`. Elle vaut maintenant pour les deux appels de go. GM32 (« sans fils de télémétrie ») n'était
tenue que parce que la télémétrie de cet hôte est déjà `off`. C'est le témoin « appelant », avec un `HOME` neuf, qui la contrôle
désormais.

**Validation** : le défaut a été trouvé après « Je valide ». Réponse « Je valide » à « Valides-tu la correction de go version
(rejeu 27) ? » (relevé `date -u` juste après la réponse : 2026-12-07T11:03:45Z). La correction est validée, et le chapitre reste
clos.
