# Brique 13a, volet rpm/deb : protocole et prédictions de l'étape `deb` (12/11/2026, avant tout lancement)

**Ouverture.** Question posée : « J'ouvre le volet rpm/deb des licences maintenant ? » ; réponse du propriétaire : « Oui, ouvre-le »
(reçue après le `date -u` de 19:34:52 UTC). Ce fichier est écrit avant tout lancement de l'étape `deb` ; elle attend un accord nommé.

## Ce que le volet doit couvrir (docs/03, ligne « Licences » ; README de 13a, « Reste à faire »)
- licences des métadonnées des paquets construits, normalisées en SPDX (DEP-5 pour le deb, champ `License` pour le rpm) ;
- `.dsc` et SRPM en referrer dans Zot ;
- tâche de confiance signée dans Tekton.

**Premier pas, seul préparé ici** : le deb, sur l'hôte, sans réseau, ni cluster, ni Zot, ni VM. Le rpm attend le premier rpm de la
05 (S1, après S5b). Les referrers écrivent dans Zot : après S5b, sur accord à part. Le `.dsc` du cache
(`~/.cache/supply-chain-poc/packaging/`, sha256 `9050679e…`, celui du banc A2) n'est pas celui de la pipeline de la 06
(`s4d.sh` 232 : le `.dsc` y diffère) : à trancher à l'étape des referrers.

## Étape `deb` de [`paquets.sh`](../paquets.sh)
1. Le deb des deux builds de S3 de la 06 (`s3-comparaison.log` : `0b489d43…`, mêmes octets que le deb du banc A2) est lu dans
   `~/.cache/supply-chain-poc/08/travail/s3-06/build-1/` ; sha256 épinglé dans le script, sinon KO.
2. [`paquets.py`](../paquets.py) le lit sans rien extraire sur disque ni exécuter : membres ar exigés dans l'ordre
   (`debian-binary` à « 2.0 », `control.tar.xz`, `data.tar.xz`), `./control`, puis `./usr/share/doc/<Package>/copyright`, fichier
   ordinaire exigé.
3. Analyse DEP-5 1.0 : en-tête `Format` exigé (sinon NOASSERTION) ; `Files`, `Copyright` et `License` exigés dans chaque paragraphe
   `Files` ; texte présent pour chaque licence nommée ; « and » / « or » réécrits en `AND` / `OR` ; « with » et la virgule refusés
   (non traités, jamais devinés) ; aucun nom DEP-5 traduit (`Expat`, `GPL-2+`… restent tels quels). Expression du paquet : AND des
   paragraphes `Files`. Sortie : SBOM CycloneDX à un composant, `pkg:deb/debian/<nom>@<version>?arch=<arch>`.
4. Verdict par [`licences.py`](../licences.py), même [politique](../policy.json), liste SPDX 3.27.0 du nixpkgs épinglé ; prédicat
   archivé dans `paquets-deb.licences.json`.
5. Comparaison du copyright du deb avec `poc/packaging/debian/copyright` (écart nommé, sans arrêt).
6. Quatre témoins négatifs, copyright synthétiques écrits par l'étape : GPL (refus de la politique), sans `Format` (NOASSERTION),
   paragraphe sans `License` (refus de l'analyse), `Expat` (identifiant invalide).

**Lu avant d'écrire ces prédictions** (à ne pas compter comme mesure) :
- `licences.py` compare les opérateurs sans la casse (`peek().upper() == op`, ligne 60) : un « and » minuscule est accepté et
  réécrit en `AND`. La prédiction du brouillon (« refusé sans normalisation ») était fausse ; elle n'est pas reprise.
- Les membres ar du vrai deb ont été listés à sec (noms et tailles seulement) : `debian-binary`, `control.tar.xz`, `data.tar.xz`.
- Le banc fabrique un deb dont le copyright est `poc/packaging/debian/copyright` : l'expression qu'en tire `paquets.py` est donc
  connue ; ce qui reste à mesurer, c'est le copyright **du deb construit**.

## Banc hors réseau
[`paquets-essai-local.sh`](paquets-essai-local.sh) ([journal](paquets-essai-local.log)) : debs synthétiques (ar et tar.xz par python3),
copie de `paquets.sh` avec `DEB_SHA`, `R` et `T` remplacés. Neuf cas au code attendu : nominal (0) ; copyright GPL, copyright en lien
symbolique, copyright absent, `data.tar.zst`, membre ar en plus, sha256 différent (1) ; puis deux cas où les témoins échouent pour
une autre raison, qui doivent donner KO (1) : trace Python de `paquets.py` en mode `dep5`, motif attendu changé. Chaque témoin a son
étage (analyse ou politique) et son motif attendus ; tout autre échec est un KO (sur relecture du conseiller : la première version
comptait tout code non nul comme un refus). Rien n'est écrit dans `resultats/` ni dans `chrono.tsv` de 13a. Non couverts : un
`control.tar.zst`, un DEP-5 à virgules ou à « with », un copyright non UTF-8. Limites de l'analyse, refus fermés ou oublis
connus : un DEP-5 valide dont `Files:` ou `Copyright:` commence par une ligne vide (valeur sur les lignes suivantes) est refusé ;
un champ `License` du paragraphe d'en-tête est ignoré.

## Prédictions
| # | Prédiction | Confiance |
|---|---|---|
| P1 | Le deb du cache a le sha256 épinglé `0b489d43…` | Haute : `s3-comparaison.log` ; même valeur relevée à sec dans le cache |
| P2 | `control` : `sample-app` `1.0.0-1` `amd64` ; membres ar dans l'ordre exigé | Haute : membres listés à sec ; `control` non lu |
| P3 | Le copyright du deb est identique à `poc/packaging/debian/copyright` (`20c9dd35…`) | Haute : `dh_installdocs` le copie ; fichier inchangé depuis 4b9722e (29/10), avant S3 (10/11) |
| P4 | Expression du paquet `Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)` ; 0 erreur, 0 NOASSERTION, 0 invalide | Haute si P3 tient (banc sur le même texte) |
| P5 | Les quatre témoins sont refusés, comme au banc | Haute |

## Ce que l'étape ne mesure pas
- les licences **conclues** : rien ne vérifie que les trois paragraphes couvrent tous les fichiers du paquet (ScanCode, brique 13b) ;
- les licences des paquets du buildroot (Debian ou EL9), ni `fedora-license-data` (sans verdict au doc 04) ;
- l'espace de noms `debian` du purl désigne la distribution cible, pas l'éditeur : notre paquet n'est pas un paquet Debian.

## Estimation
Premier pas (deb, hors cluster) : ~0,2 pw. Volet complet (rpm, referrers, tâche signée) : dans les ~7 pw de la phase Packaging
(README, ligne 75 ; 05, 06, 09, 13a).

## Résultats de `deb` : lancement le 12/11/2026 à 19:43:12 UTC, fin à 19:43:13 UTC (`chrono.tsv`), code 0

Accord : « Oui, lance deb » à « Je lance deb ? (paquets.sh, commit c444a8b) » ; HEAD c444a8b, arbre propre, contrôlés à 19:43:10 UTC.
Journal : [`paquets-deb.log`](paquets-deb.log) ; prédicat : [`paquets-deb.licences.json`](paquets-deb.licences.json). Résultats écrits à
partir de 19:43:35 UTC.

| # | Résultat |
|---|---|
| P1 | **Tenue.** sha256 du deb `0b489d438370ddb6…` égal à l'épinglé, 1 952 080 octets |
| P2 | **Tenue.** `control` : `sample-app` `1.0.0-1` `amd64` ; membres ar dans l'ordre exigé (sinon `paquets.py` aurait refusé) |
| P3 | **Tenue.** Copyright du deb : sha256 `20c9dd35…`, 3 333 octets, identique à `poc/packaging/debian/copyright` |
| P4 | **Tenue.** DEP-5 1.0, 6 paragraphes, 3 paragraphes `Files` ; expression `Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)` ; `licences.py` code 0 : 0 erreur, 0 avertissement, 0 NOASSERTION, 0 invalide, liste SPDX 3.27.0 |
| P5 | **Tenue.** Les quatre témoins sont refusés à l'étage et au motif attendus : `t-gpl` (deny), `t-sans-format` (NOASSERTION), `t-sans-license` (analyse : champ manquant), `t-expat` (identifiant SPDX inconnu) |

- Le prédicat porte le sha256 de la politique calculé par `licences.py` sur son JSON trié (`b9f47d89…`) ; le journal donne celui du
  fichier (`dc284d67…`) : deux calculs du même fichier, pas un écart.
- Ce qui est établi : la licence **déclarée** du deb construit, lue dans le paquet lui-même, est conforme à la politique de 13a.
  Rien n'établit que les trois paragraphes couvrent tous les fichiers du paquet (licences conclues : 13b).
- Suite du volet : rpm après S1 de la 05 ; `.dsc` et SRPM en referrer après S5b (accord à part) ; tâche de confiance signée.

## Étape `modules` (ajoutée à sec le 12/11/2026 après le passage de `deb`, sur « continue »), NON LANCÉE

**Pourquoi.** `deb` établit la licence **déclarée** par le copyright. Le binaire Go dit lui-même ce qui y est compilé : ses
informations de build (module principal, dépendances, version de Go, réglages) restent lisibles malgré `-s -w -trimpath`. Les
rapprocher des paragraphes `Files` vérifie que chaque dépendance compilée a une licence déclarée qui lui est propre.

**Ce que fait l'étape** ([`paquets.sh`](../paquets.sh) `modules`, [`paquets.py`](../paquets.py) `modules`) : hôte seul, sans réseau ;
même deb, sha256 épinglé ; chaque fichier de `./usr/bin` est lu en mémoire, jamais exécuté ; en-tête `\xff Go buildinf:` exigé une
seule fois, au format de go1.18 et après (sinon refus) ; pour chaque dépendance, le **dernier** paragraphe `Files` qui couvre
`vendor/<module>/…` s'applique, comme en DEP-5 : KO s'il n'y en a pas, ou si seul `Files: *` la couvre (elle prendrait la licence du
projet) ; un paragraphe `vendor/` sans module compilé est un ÉCART ; la bibliothèque standard de Go, compilée mais hors des sources
donc hors du copyright, est toujours un ÉCART, avec le champ `Built-Using` du `control`. Témoin : le même deb, copyright privé du
paragraphe de `chi`, réécrit dans le dossier de travail (0700, effacé à la fin) : il doit donner un KO sur `chi`.

**Banc hors réseau** ([`paquets-modules-essai-local.sh`](paquets-modules-essai-local.sh), [journal](paquets-modules-essai-local.log)) :
un programme Go à une dépendance vendorisée, compilé avec le Go 1.24.7 de mise (`GOPROXY=off`, options de `debian/rules`) ;
`paquets.py` lit les mêmes path, mod, dep, version de Go et nombre de réglages que `go version -m` ; six debs synthétiques au code et
au motif attendus : dépendance vendorisée sous le nom de `chi` avec le copyright du dépôt et `TEMOIN_DEP` d'origine (0 : `chi` couverte,
témoin refusé ; c'est le texte réel sur lequel le témoin tournera, P3 l'ayant mesuré identique à celui du deb), nominal 0, sans
paragraphe propre 1, paragraphe orphelin 0 avec ÉCART, script sans informations de build 1, en-tête en double 1 (cas `chi` ajouté sur
relecture du conseiller). Le banc de `deb`, rejoué après ces changements, reste à neuf cas tenus ([journal](paquets-essai-local.log)).
Non couverts : un remplacement de module (`=>`, refusé sans être essayé), le format d'avant go1.18, un binaire non Go dans `./usr/bin`
d'un vrai paquet.

**Lu avant de prédire** : `go.mod` de sample-app (`require github.com/go-chi/chi/v5 v5.2.3`, seule dépendance) ; `s3-build-1.buildinfo`
de la 06 (`golang-1.24-go (= 1.24.4-1)`) ; `debian/control` du dépôt (pas de `Built-Using`) ; `debian/rules` (`-mod=vendor -trimpath`,
`-ldflags "-s -w -buildid= -X main.Version=…"`). Le contenu de `./usr/bin` du vrai deb n'a été listé que par noms et tailles.
Mesuré au banc, sur relecture du conseiller : avec `-trimpath`, Go 1.24.7 n'enregistre pas `-ldflags` ; les 7 réglages sont
`-buildmode=exe`, `-compiler=gc`, `-trimpath=true`, `CGO_ENABLED=0`, `GOARCH=amd64`, `GOOS=linux`, `GOAMD64=v1`.

| # | Prédiction | Confiance |
|---|---|---|
| M1 | Un seul fichier dans `./usr/bin` (`sample-app`), informations de build lisibles au format de go1.18 et après | Haute |
| M2 | Version de Go `go1.24.4` (golang-1.24 de Debian 13 au build de S3) | Moyenne : la chaîne exacte n'est pas lue |
| M3 | `path` et `mod` `example.com/supply-chain/sample-app` ; une seule dépendance, `github.com/go-chi/chi/v5 v5.2.3` | Haute : go.mod |
| M4 | `chi` couverte par le paragraphe `vendor/github.com/go-chi/chi/v5/*` (MIT) : OK, aucun paragraphe orphelin | Haute |
| M5 | ÉCART de la bibliothèque standard, `Built-Using` absent | Haute |
| M6 | Les réglages de build portent `-trimpath=true` et `CGO_ENABLED=0`, et pas `-ldflags` (non enregistré avec `-trimpath`) | Moyenne : mesuré avec go1.24.7 au banc, pas avec go1.24.4 |
| M7 | Le témoin sans paragraphe de `chi` donne un KO sur `chi` | Haute |

**Limites de l'analyse** : un paragraphe large (`Files: vendor/*`, ou une liste qui contient `*` et d'autres motifs) compte comme
propre pour toute dépendance qu'il couvre ; un `control` sans `Package` donne une trace Python au lieu d'un REFUS (code 1 : refus
fermé quand même).

**Ce que l'étape ne mesure pas** : les paquets npm intégrés à `web/dist` (`marked`), invisibles dans les informations de build de Go ;
la licence de la bibliothèque standard elle-même (seule sa présence est constatée) ; ce que Debian attend pour elle (`Built-Using`,
`Static-Built-Using`), non relu.

## Résultats de `modules` : lancement le 12/11/2026 à 19:53:09 UTC, fin à 19:53:11 UTC (`chrono.tsv`), code 0

Accord : « Oui, lance modules » à « Je lance modules ? (paquets.sh, commit ce49cf0) » ; HEAD ce49cf0, arbre propre, contrôlés à
19:53:09 UTC. Journal : [`paquets-modules.log`](paquets-modules.log). Résultats écrits à partir de 19:53:28 UTC.

| # | Résultat |
|---|---|
| M1 | **Tenue.** Un seul fichier dans `./usr/bin` : `sample-app`, 5 906 320 octets, sha256 `10d475d0…` ; informations de build lues (en-tête unique, format de go1.18 et après) |
| M2 | **Tenue.** `go1.24.4` |
| M3 | **Tenue.** `path` `example.com/supply-chain/sample-app`, `mod` le même en `(devel)` ; une seule dépendance, `github.com/go-chi/chi/v5 v5.2.3` (sans somme : build en `-mod=vendor`) |
| M4 | **Tenue.** `chi` couverte par `vendor/github.com/go-chi/chi/v5/*` (MIT) ; aucun paragraphe `vendor/` orphelin |
| M5 | **Tenue.** ÉCART de la bibliothèque standard de go1.24.4, `Built-Using` absent du `control` |
| M6 | **Tenue.** 7 réglages : `-buildmode=exe`, `-compiler=gc`, `-trimpath=true`, `CGO_ENABLED=0`, `GOARCH=amd64`, `GOOS=linux`, `GOAMD64=v1` ; pas de `-ldflags` |
| M7 | **Tenue.** Témoin sans le paragraphe de `chi` (retiré une fois) : KO sur `chi`, couverte par `Files: *` seul |

- Ce qui est établi : la seule dépendance Go compilée dans le deb a une licence déclarée qui lui est propre (MIT).
- Reste ouvert, sans décision : la bibliothèque standard de Go est compilée dans le binaire sans être déclarée nulle part dans le
  paquet (ni copyright, ni `Built-Using`). Que faire (champ `Built-Using` ou `Static-Built-Using` dans `debian/control`, mention dans
  le copyright, ou rien) est à décider avec le propriétaire ; la convention de Debian n'est pas relue. `marked` (npm, dans
  `web/dist`) n'est pas vu par cette étape.

**Note datée du 12/11/2026, écrite à 19:58:04 UTC : Décision du 12/11/2026 sur la bibliothèque standard de Go.** Elle complète, sans le réécrire, « la convention de Debian
n'est pas relue » des résultats de `modules`.
- **Lu ce soir** : Policy 4.7.4.1, §7.8 (`Built-Using` réservé aux licences qui imposent de garder les sources incorporées, pas au
  suivi des reconstructions) ; §2.3 (notices des fichiers compilés dans le binaire à reprendre dans `copyright` quand la licence
  l'exige) ; `deb-control(5)` de dpkg 1.22.22 (`Static-Built-Using`, depuis dpkg 1.21.3, pour les liaisons statiques dont Go) ; tag
  lintian `missing-static-built-using-field-for-golang-package` (info) ; `debian/copyright` de hugo dans trixie, lu en partie, sans
  mention de la bibliothèque standard. Clause de redistribution binaire de la LICENSE de Go lue dans le Go 1.24.7 de mise, pas dans
  le `golang-1.24` 1.24.4-1 qui a compilé le deb. Aucune conclusion de conformité juridique : elle revient au propriétaire.
- **Options proposées** : (1) `Static-Built-Using` dans `debian/control` ; (2) notice de Go dans le paquet ; (3) composant
  « bibliothèque standard » dans le prédicat de licences de 13a, sans toucher au deb ; (4) ne rien faire.
- **Question** : « Quel ordre retiens-tu pour la bibliothèque standard de Go ? » ; **réponse du propriétaire** : « Axe 3, puis 1+2 ».
- **Conséquence** : l'axe 3 se prépare maintenant (prédictions, banc, accord nommé) ; les axes 1 et 2 iront ensemble dans une seule
  révision du paquet, **après S5b** (`poc/packaging/` est lu par `s4c.sh` et comparé par `s4d.sh` ; le changer change le deb
  `0b489d43…` et le sujet du rebuild, de la VSA et de S5b), avec les mesures de la 06 à refaire une fois ; le spec du rpm suivra la
  même décision avant son premier build.

## Étape `stdlib` (axe 3, décision « Axe 3, puis 1+2 »), ajoutée à sec le 12/11/2026, NON LANCÉE

**Ce que fait l'étape** ([`paquets.sh`](../paquets.sh) `stdlib`, [`paquets.py`](../paquets.py) `stdlib`) : hôte seul, sans réseau, le
deb n'est pas modifié. Le paquet `golang-1.24-src_1.24.4-1_all.deb` de la fermeture restaurée de S3 de la 06 (build 1) a son sha256
épinglé (`c396bc2c…`), recoupé avec `poc/packaging/verrou-deb.txt` et avec la ligne `golang-1.24-src (= 1.24.4-1)` de
`s3-build-1.buildinfo`. `paquets.py stdlib` exige une seule version de Go dans `./usr/bin` du deb, égale à la version amont du
paquet (époque et révision Debian retirées), puis met le copyright DEP-5 de ce paquet en second composant du SBOM
(`pkg:deb/debian/golang-1.24-src@1.24.4-1?arch=all`), à côté du composant du deb. `licences.py` juge les deux. Témoin, joué **avant** l'appel principal : le
deb de l'application à la place du paquet de Go, refus exigé. Un verdict non conforme donne `bilan : KO`, code 1, prédicat archivé tel
quel.

**Analyse souple pour le seul copyright de Debian** (sur relecture du conseiller, avant tout lancement) : pour ce composant, `Files` et
`Copyright` comptent aussi quand leur valeur commence à la ligne suivante (DEP-5 valide), et l'analyse ne s'arrête plus au premier
défaut : chaque paragraphe `Files` est journalisé avec son nom de licence, chaque défaut (« with », virgule, champ manquant, texte
absent) est listé, puis un seul refus en donne le nombre, sans composant écrit. Les modes `deb` et `dep5`, déjà mesurés, gardent
l'analyse stricte. Un seul lancement donne ainsi la liste complète de ce qu'il faudrait traduire ou curer.

**Ce que vaut ce composant** : la licence que Debian déclare pour **tout** le paquet source de la bibliothèque standard, fichiers non
compilés compris (tests, outils) : une borne haute, pas la licence des seuls fichiers compilés dans le binaire.

**Banc hors réseau** ([`paquets-stdlib-essai-local.sh`](paquets-stdlib-essai-local.sh), [journal](paquets-stdlib-essai-local.log)) :
programme Go compilé avec le Go 1.24.7 de mise, faux `golang-1.24-src` ; sept cas au code et au motif attendus : nominal 0 ; époque
`2:` 0 ; version amont différente 1 (refus) ; paquet mal nommé 1 (refus) ; licence `Expat` 1 (verdict non conforme, prédicat archivé) ;
`Files` et `Copyright` à la ligne suivante 0 ; deux défauts dans deux paragraphes 1, les deux listés et journalisés (deux derniers
cas ajoutés sur relecture du conseiller).
Les bancs de `deb` (neuf cas) et de `modules` (six debs) sont rejoués après ces changements, tenus. Non couverts : plusieurs versions
de Go dans `./usr/bin` ; un purl avec époque garde le « : » non encodé (limite, sans effet sur 1.24.4-1).

**Lu avant de prédire** : sha256 du paquet dans la fermeture (deux copies, `c396bc2c…`, 21 182 488 octets) ; membres ar ; noms des
fichiers sous `doc/` : `./usr/share/doc/golang-1.24-src/copyright`, 16 932 octets, **contenu non lu** ; pas de `LICENSE` sous
`./usr/share/go-1.24/` à ce niveau de l'arborescence (filtre de noms, non exhaustif).

| # | Prédiction | Confiance |
|---|---|---|
| S1 | Le paquet a le sha256 épinglé, présent dans le verrou et dans le buildinfo | Haute : relevé à sec |
| S2 | `golang-1.24-src` `1.24.4-1` `all` ; `go1.24.4` du binaire égal à la version amont | Haute (M2) |
| S3 | Le copyright de `golang-1.24-src` est au format DEP-5 1.0 | Moyenne : non lu |
| S4 | L'analyse souple l'accepte (ni « with », ni virgule, texte présent pour chaque licence) ; sinon tous les défauts sont listés | Faible : 16 932 octets, plusieurs paragraphes probables |
| S5 | Si S4 tient : l'expression contient `BSD-3-Clause` (licence du projet Go), et le verdict n'est pas conforme sur au moins un nom DEP-5 hors SPDX ou hors politique : `bilan : KO`, code 1 | Faible |
| S6 | Le témoin est refusé (« n'est pas un paquet golang-X.Y-src ») | Haute |

Un KO à S4 ou S5 est un résultat, pas une panne : il dirait ce qu'il faut traduire ou curer pour déclarer la bibliothèque standard,
sans changer le deb. Rien de ce que l'étape écrit n'est relancé sans nouvel accord.

*Note datée du 12/11/2026, écrite à 20:03:49 UTC* : la limite écrite pour l'étape `deb` (« un DEP-5 valide dont `Files:` ou `Copyright:`
commence par une ligne vide est refusé ») vaut toujours pour les modes `deb` et `dep5` ; elle ne vaut plus pour le composant de la
bibliothèque standard de l'étape `stdlib`, analysé en mode souple (voir cette étape).

## Résultats de `stdlib` : lancement le 12/11/2026 à 20:05:09 UTC, code 1 (`bilan : KO`, attendu par S5), sans ligne « fait »

Accord : « Oui, lance stdlib » à « Je lance stdlib ? (paquets.sh, commit 7cffdb1) » ; HEAD 7cffdb1, arbre propre, contrôlés à
20:05:09 UTC. Dernière ligne du journal à 20:05:11 UTC (`date -u` de la commande) ; `chrono.tsv` n'a pas « 13a paquets stdlib fait » :
le lanceur s'arrête sur le code 1 (`set -euo pipefail`). Journal : [`paquets-stdlib.log`](paquets-stdlib.log) ; prédicat archivé tel
quel : [`paquets-stdlib.licences.json`](paquets-stdlib.licences.json). Résultats écrits à partir de 20:05:55 UTC.

| # | Résultat |
|---|---|
| S1 | **Tenue.** sha256 `c396bc2c…` (21 182 488 octets), présent dans `verrou-deb.txt` et dans `s3-build-1.buildinfo` |
| S2 | **Tenue.** `golang-1.24-src` `1.24.4-1` `all` ; `go1.24.4` du binaire égal à la version amont |
| S3 | **Tenue.** Copyright de `golang-1.24-src` : sha256 `a739b83e…`, 16 932 octets, DEP-5 1.0, 22 paragraphes, dont 14 `Files` |
| S4 | **Tenue.** L'analyse souple l'accepte sans défaut ; trois paragraphes `Files` ont leur valeur à la ligne suivante : l'analyse stricte les aurait refusés (correctif du conseiller décisif) |
| S5 | **Tenue en partie.** Verdict non conforme, `bilan : KO`, code 1 : tenu. « L'expression contient `BSD-3-Clause`, licence du projet Go » : **non tenue telle qu'écrite** ; Debian nomme la licence du projet « Go » (`Files: *` et 6 autres paragraphes) ; `BSD-3-clause` ne couvre que `src/cmd/trace/static/*` |
| S6 | **Tenue.** Témoin refusé avant l'appel principal (« sample-app n'est pas un paquet golang-X.Y-src ») |

**Noms de licence du copyright de Debian**, confrontés à la liste SPDX 3.27.0 et à la politique de 13a (lecture du journal et des
deux fichiers, après le lancement) :
- hors SPDX : `Go` (7 paragraphes, dont `Files: *` et `debian/*`), `FreeBSD` (`src/debug/elf/elf.go`, `src/cmd/link/internal/ld/elf.go`),
  `MPEG` (`src/image/jpeg/idct.go`), `noderivs` (`src/image/png/testdata/pngsuite/*`), `BSD-3-clause-svgpan` (un fichier de pprof) ;
- SPDX mais absent de la politique : `X11` (fichiers de `src/cmd/internal/objabi/`) ;
- SPDX et autorisés : `Apache-2.0` (pprof vendorisé dans `src/cmd`), `BSD-3-clause`.
`licences.py` ne signale que le premier identifiant invalide (`Go`) ; les autres viennent de cette lecture.

**Ce que cela dit, sans décision** :
- La bibliothèque standard n'est pas déclarable telle quelle par la chaîne de 13a : il faudrait, au moins, traduire `Go` (texte de la
  licence non relu ici, à comparer à `BSD-3-Clause`), et traiter les autres noms ou les écarter.
- Plusieurs paragraphes portent sur des fichiers qui ne sont sans doute pas compilés dans `sample-app` (données de test, outils de
  `src/cmd`) : la borne haute surcharge l'expression ; restreindre aux paquets compilés demanderait la liste des paquets du binaire,
  que les informations de build ne donnent pas.
- Le composant du deb reste conforme (`ok`), comme dans `deb`.
- La suite (curation revue au sens de 13a, restriction aux fichiers compilés, autre source de licence) est à décider avec le
  propriétaire ; rien n'est relancé.

## Traduction du nom DEP-5 « Go » (préparée à sec le 12/11/2026 à partir de 20:07 UTC, « Oui, prépare-la »), NON APPLIQUÉE, NON LANCÉE

**Écart avec le message précédent** : ce n'est pas « le mécanisme de curation existant de 13a ». Dans `licences.py`, une curation est
indexée par purl et remplace **toute** l'expression d'un composant ; une curation du seul nom « Go » n'y entre pas (il faudrait aussi
trancher `FreeBSD`, `MPEG`, `noderivs`, `BSD-3-clause-svgpan` et `X11`). Ce qui est préparé est une **traduction par nom**, dans
`paquets.py`, réservée au mode souple (composant de la bibliothèque standard). `licences.py` et `policy.json` ne changent pas. Le README
de 13a place les curations dans un dépôt `ort-config` ; ce fichier-ci, [`traductions-dep5.json`](../traductions-dep5.json), est dans la
brique : écart nommé.

**Règle** : un nom n'est traduit que si (1) l'entrée vise le même paquet et la même version, (2) le sha256 du paragraphe `License`
autonome de ce nom, sous la forme de `texte_licence()` (nom, puis lignes de continuation telles que `paragraphes()` les rend), est égal
à la preuve, et (3) l'entrée est revue (`revue` non vide). Sinon le nom reste tel quel et `licences.py` le refuse. L'étape journalise
pour chaque nom de l'expression : identifiant SPDX ou non, classe dans la politique (le tableau fait à la main après `stdlib` devient
une mesure archivée).

**Lu pour la preuve** (copyright de `golang-1.24-src` 1.24.4-1, paquet au sha256 épinglé ; texte non reproduit ici) :
- un seul paragraphe `License: Go` autonome, 42 lignes de continuation ; preuve `6ce83989…` (calculée par le code de l'étape) ;
- comparaison de mots normalisés (minuscules, ponctuation retirée ; **pas** la correspondance de SPDX) avec `BSD-3-Clause` de la liste
  3.27.0 : mêmes clauses ; écarts : la ligne de copyright, « Google Inc. » dans la clause 3, « OWNER » au lieu de « HOLDER » ; le
  modèle SPDX les couvre (`organizationClause3`, motif lu en entier, 848 caractères, essayé sur la phrase de Go : accepté ;
  `copyrightHolderLiability`, motif `.+`) ;
- **en plus** : une concession de brevets de Google (131 mots), avec résiliation en cas de litige de brevets ; rédaction différente du
  `PATENTS` du Go 1.24.7 de mise (202 mots, ratio de mots 0,72), même nature. Elle n'est pas dans `BSD-3-Clause`.

**Entrée préparée** : `Go` -> `BSD-3-Clause`, `revue: null`. Traduire ainsi laisse la concession de brevets hors de l'expression :
savoir si c'est acceptable est une lecture juridique, au propriétaire. Sa réponse sera la revue ; aucun relecteur n'est écrit avant.

**Banc** ([journal](paquets-stdlib-essai-local.log)) : onze cas au code et au motif attendus, dont quatre de traduction : texte égal à
la preuve et revue (appliquée, 0) ; un mot changé (non appliquée, 1) ; entrée non revue (non appliquée, 1) ; autre version du paquet
(ignorée, 1). Bancs de `deb` (neuf cas) et `modules` (six debs) rejoués, tenus : modes `deb` et `dep5` inchangés.

**Si la traduction est revue puis l'étape relancée** (prédictions, avant tout lancement) :
| # | Prédiction | Confiance |
|---|---|---|
| T1 | `traduction Go -> BSD-3-Clause : appliquée`, texte au sha256 `6ce83989…` | Haute : calculée sur le même paquet |
| T2 | Les sept paragraphes `Go` deviennent `BSD-3-Clause` ; les statuts journalisés : `FreeBSD`, `MPEG`, `noderivs`, `BSD-3-clause-svgpan` hors SPDX, `X11` hors politique, `Apache-2.0` et `BSD-3-Clause` autorisés | Haute : lecture du passage de 20:05:09 UTC |
| T3 | `bilan : KO`, code 1 : `licences.py` s'arrête au premier nom invalide restant | Haute |

*Note datée du 12/11/2026, écrite à 20:12:28 UTC* : **revue de la traduction « Go » -> `BSD-3-Clause`.** Question : « Tu valides « Go » →
BSD-3-Clause, brevets hors de l'expression ? » ; réponse du propriétaire : « Oui, je valide ». Inscrite dans `traductions-dep5.json`
(champ `revue`), preuve inchangée (`6ce83989…`). L'étape `stdlib` n'est pas relancée : accord nommé attendu ; T1 à T3 tiennent lieu de
prédictions.

## Résultats de la relance de `stdlib` : 12/11/2026, 20:13:36 UTC, code 1 (`bilan : KO`, attendu par T3), sans ligne « fait »

Accord : « Oui, relance stdlib » à « Je relance stdlib ? (paquets.sh, commit a69ab7a) » ; HEAD a69ab7a, arbre propre, contrôlés à
20:13:36 UTC. Dernière ligne du journal à 20:13:38 UTC (`date -u` de la commande). Le premier passage (20:05:09 UTC) est conservé tel
quel dans [`paquets-stdlib-premier-passage.log`](paquets-stdlib-premier-passage.log) et
[`paquets-stdlib-premier-passage.licences.json`](paquets-stdlib-premier-passage.licences.json) (copies égales à celles de a69ab7a) ;
[`paquets-stdlib.log`](paquets-stdlib.log) et [`paquets-stdlib.licences.json`](paquets-stdlib.licences.json) sont ceux de la relance.
Résultats écrits à partir de 20:13:55 UTC.

| # | Résultat |
|---|---|
| T1 | **Tenue.** `traduction Go -> BSD-3-Clause : appliquée`, texte au sha256 `6ce83989…`, revue citée au journal |
| T2 | **Tenue.** Les sept paragraphes `Go` sont rendus en `BSD-3-Clause` ; statuts journalisés : `FreeBSD`, `MPEG`, `noderivs`, `BSD-3-clause-svgpan` hors SPDX ; `X11` SPDX, hors politique ; `Apache-2.0`, `BSD-3-Clause` (et `BSD-3-clause`) autorisés |
| T3 | **Tenue.** `licences.py` code 1, une erreur : premier identifiant invalide restant, `FreeBSD` ; composant du deb toujours `ok` |

**Ce qui reste pour déclarer la bibliothèque standard**, d'après les statuts archivés (sans décision) : `FreeBSD` (deux fichiers ELF,
dont `src/debug/elf/elf.go`), `MPEG` (`src/image/jpeg/idct.go`), `noderivs` (données de test de `image/png`), `BSD-3-clause-svgpan`
(un fichier de pprof sous `src/cmd`) : quatre noms hors SPDX ; `X11` (fichiers de `src/cmd/internal/objabi`) : absent de la politique.
Plusieurs de ces fichiers ne sont sans doute pas compilés dans `sample-app` (données de test, outils de `src/cmd`) ; ce n'est pas mesuré.

## Étape `noms` : étude des noms restants (préparée à sec le 12/11/2026 à partir de 20:15 UTC, « Oui, prépare-la »), NON LANCÉE

**But** : donner au propriétaire, pour les noms qui empêchent de déclarer la bibliothèque standard (`FreeBSD`, `MPEG`, `noderivs`,
`BSD-3-clause-svgpan` hors SPDX, `X11` hors politique), deux mesures : (1) les paragraphes qui les portent concernent-ils du code lié
dans `sample-app` ? (2) leur texte correspond-il à un texte SPDX ? Aucun SBOM, aucun verdict ; l'étape ne change ni le deb ni
`licences.py`, `policy.json` ou `traductions-dep5.json`.

**Méthode** ([`paquets.sh`](../paquets.sh) `noms`, [`paquets.py`](../paquets.py) `noms`) : mêmes deb et paquet de Go, sha256 épinglés,
verrou et buildinfo recoupés. Chaque motif d'un paragraphe `Files` est classé : `debian/` (empaquetage, hors binaire) ; `src/cmd/`
(outils de la chaîne : un paquet sous `cmd/` n'est pas importable hors de `cmd`) ; `…/testdata/` (ignoré par `go build`) ; sinon le
paquet de la bibliothèque standard, cherché dans le binaire du deb par « `\0<paquet>.` » (chaque nom de la table des fonctions suit un
octet nul ; mesuré au banc : la table reste dans un binaire `-s -w`, `image/png` importé 24 occurrences, `image/jpeg` non importé 0 ;
`debug/elf` à 0 vient d'un essai à la main, pas du banc archivé) ; un joker dans le chemin du dossier (dont `Files: *`) est « indéterminé » et compte comme lié. Témoins : `runtime` et
`fmt` présents, `cmd/link/internal/ld` absent, sinon refus. Comparaison des textes : mots normalisés (pas la correspondance de SPDX)
entre le paragraphe `License` autonome et les candidats `BSD-2-Clause-FreeBSD`, `BSD-2-Clause-Views`, `BSD-2-Clause` (pour `FreeBSD`),
`BSD-3-Clause` (pour `BSD-3-clause-svgpan`), `X11` et `MIT` (pour `X11`) ; `MPEG` et `noderivs` sans candidat.

**Limites** : un paquet présent ne veut pas dire que le fichier nommé par le motif est compilé (contraintes d'architecture ou de
système, fichiers `_test`) ; chaque motif lié est donc journalisé en entier, pour que le propriétaire voie ce qui fait pencher un
paragraphe (pas de classement par suffixe). Une fonction entièrement intégrée (inlined) peut ne pas laisser son nom ; un paquet lié seulement par ses types ou ses
constantes peut n'avoir aucune fonction ; le classement `cmd` et `testdata` repose sur les règles de `go build`, pas sur une mesure.

**Banc hors réseau** ([`paquets-noms-essai-local.sh`](paquets-noms-essai-local.sh), [journal](paquets-noms-essai-local.log)) :
programme Go qui importe `image/png` et pas `image/jpeg` ; trois cas au code et au motif attendus (nominal 0 : `image/png` lié,
`image/jpeg`, `cmd`, `testdata` et `debian` non liés, `*` lié, texte `X11` identique au texte SPDX ; binaire qui n'est pas du Go 1 ;
témoin contredit 1 ; le cas nominal exige la ligne entière « motif lié : src/image/png/reader.go »). Défaut trouvé par le banc et corrigé avant tout commit : une variable locale `noms` de `main()` masquait la
fonction (renommée `etude_noms`). Bancs de `deb`, `modules` et `stdlib` rejoués ; celui de `stdlib` vérifie désormais chaque
substitution au lieu d'un compte de lignes (l'étape `noms` en ajoutait deux).

| # | Prédiction | Confiance |
|---|---|---|
| N1 | Témoins tenus : `runtime` et `fmt` présents, `cmd/link/internal/ld` absent | Haute |
| N2 | Non liés : les paragraphes `BSD-3-clause-svgpan` et `Apache-2.0` (pprof, `cmd`), `BSD-3-clause` (`cmd/trace`), `noderivs` et les trois `Go` de `testdata`, `Go` de `debian/*` ; et `X11` | Haute, sauf `X11` : faible, sa liste de fichiers est coupée à 120 caractères au journal de `stdlib` (quatre fichiers vus, tous sous `src/cmd/internal/objabi/`) ; s'il en a hors de `src/cmd/`, il peut sortir lié |
| N3 | `MPEG` (`image/jpeg`) et `FreeBSD` (`debug/elf` et `cmd/link`) non liés : 0 occurrence | Moyenne : `sample-app` est un serveur web, ces paquets ne sont pas importés à ma connaissance |
| N4 | Liés : `Files: *` (indéterminé) et le paragraphe `Go` de `math` ; `math/cmplx` non lié | Moyenne |
| N5 | Donc aucun des cinq noms à trancher ne porte sur du code lié, si N2 et N3 tiennent | Moyenne |
| N6 | `X11` : ratio proche de 1 avec le texte SPDX `X11` ; `FreeBSD` : ratio le plus haut avec `BSD-2-Clause-FreeBSD` ou `BSD-2-Clause-Views` ; `BSD-3-clause-svgpan` : proche de `BSD-3-Clause` | Faible : textes non lus |

## Résultats de `noms` : 12/11/2026, 20:23:00 UTC, fin 20:23:02 UTC (`chrono.tsv`), code 0

Accord : « Oui, lance noms » à « Je lance noms ? (paquets.sh, commit e259a05) » ; HEAD e259a05, arbre propre, contrôlés à 20:23:00 UTC.
Journal : [`paquets-noms.log`](paquets-noms.log). Résultats écrits à partir de 20:23:33 UTC.

| # | Résultat |
|---|---|
| N1 | **Tenue.** `runtime` 1 909, `fmt` 72, `cmd/link/internal/ld` 0 |
| N2 | **Tenue, sauf `X11` : non tenue.** Non liés comme prédit : `Apache-2.0`, `BSD-3-clause-svgpan`, `BSD-3-clause` (`cmd`), `noderivs` et les trois `Go` de `testdata`, `Go` de `debian/*`. Mais le paragraphe `X11` compte **76 motifs**, dont des fichiers de `src/runtime/` (`memclr_arm.s`, `memmove_386.s`, `memmove_amd64.s`, `memmove_arm.s`, `memmove_plan9_*.s`, `vlop_*.s`, `vlrt.go`) : **LIÉ** (`runtime` présent) |
| N3 | **Tenue.** `MPEG` (`image/jpeg` : 0) et `FreeBSD` (`debug/elf` : 0, et `cmd`) non liés |
| N4 | **Tenue.** Liés : `Files: *` (indéterminé) et les deux paragraphes `Go` de `math` (`math` : 14) ; les motifs de `math/cmplx` sont à 0 mais leur paragraphe est lié par ses fichiers de `math` |
| N5 | **Non tenue.** Un des cinq noms, `X11`, porte sur du code lié |
| N6 | **Non tenue telle qu'écrite.** `X11` : ratio 0,837 avec `X11` de SPDX (le texte de Debian n'a pas la clause du X Consortium), **0,979 avec `MIT`** (seul écart : le titre et la ligne de copyright) ; `FreeBSD` : ratio le plus haut avec `BSD-2-Clause` (0,920 ; `-Views` 0,856, `-FreeBSD` 0,849) ; `BSD-3-clause-svgpan` : 0,916 avec `BSD-3-Clause`, plus la phrase « The views and conclusions… » ; `MPEG` : 154 mots, sans candidat ; `noderivs` : pas de paragraphe autonome |

**Limite qui pèse ici** : « lié » se décide au niveau du paquet. Parmi les fichiers de `runtime` du paragraphe `X11`, la plupart sont
propres à d'autres architectures (`_arm`, `_386`, `plan9`) et ne sont pas compilés pour amd64 ; `memmove_amd64.s` l'est sans doute
(binaire amd64), mais ce n'est pas mesuré fichier par fichier.

**Ce que cela dit, sans décision** : en ne gardant que les paragraphes liés, la bibliothèque standard porterait `Go` (traduit en
`BSD-3-Clause` après revue) et `X11`. Le texte que Debian nomme `X11` est, en mots normalisés, celui de `MIT` (autorisée par la
politique), pas celui de `X11` de SPDX. Deux décisions mèneraient à une expression jugeable : une traduction revue `X11` -> `MIT`
(même règle que pour `Go`, preuve `75fce626…`), et une règle qui écarte les paragraphes non liés (à écrire, avec ses limites).

*Note datée du 12/11/2026, écrite à 20:23:33 UTC* : les résultats de `stdlib` (premier passage et relance) disent « `X11` (fichiers de
`src/cmd/internal/objabi/`) ». C'était la partie visible d'une liste coupée à 120 caractères au journal : le paragraphe `X11` couvre
aussi des fichiers de `src/runtime/` (voir ci-dessus). Les textes commités ne sont pas réécrits.

## Traduction du nom DEP-5 « X11 » (préparée à sec le 12/11/2026, « Oui, prépare-les », écrit à 20:32:00 UTC), NON APPLIQUÉE

Entrée ajoutée à [`traductions-dep5.json`](../traductions-dep5.json) : `X11` -> `MIT`, `revue: null`, preuve `75fce626…` (paragraphe
`License: X11` autonome, 17 lignes, forme de `texte_licence()` ; même empreinte que dans [`paquets-noms.log`](paquets-noms.log)). Même règle
que pour `Go` : appliquée seulement si paquet, version et texte concordent et si l'entrée est revue ; `paquets.py` ne change pas.
Lu : modèle SPDX de `MIT` (liste 3.27.0), titre en `beginOptional` ; l'étude `noms` donne, en mots normalisés, un seul écart avec `MIT`
(titre et ligne de copyright), et 0,837 avec `X11` de SPDX (clause du X Consortium absente). La revue du propriétaire décidera ; aucun
relecteur n'est écrit avant.

**Règle qui écarterait les paragraphes non liés : non préparée ce soir** (temps). Elle devra dire ce qu'est « lié » (au paquet, pas au
fichier : limite mesurée par `noms`), ce qu'on fait d'un motif « indéterminé », et garder la trace des paragraphes écartés ; à préparer
après `vsa`, avec ses prédictions et son banc.

*Note datée du 12/11/2026, écrite à 20:33:23 UTC* : **revue de la traduction « X11 » -> `MIT`.** Question : « Tu valides « X11 » → MIT pour le
copyright de golang-1.24-src ? » ; réponse du propriétaire : « Oui, je valide ». Inscrite dans `traductions-dep5.json` (champ `revue`),
preuve inchangée (`75fce626…`). `stdlib` n'est pas relancée : sans la règle des paragraphes non liés (à préparer après `vsa`), elle
s'arrêterait encore sur `FreeBSD`.

## Étape `lies` : règle des paragraphes non liés (préparée à sec le 12/11/2026, « Oui, prépare-les », écrit à 20:44:11 UTC), NON LANCÉE

Préparée avant `vsa`, à la demande du propriétaire (« il nous reste encore 25 minutes pour continuer sur les licences »), au lieu
d'après `vsa` comme annoncé plus haut. [`paquets.sh`](../paquets.sh) `lies` = l'étape `stdlib` avec `paquets.py --lies` ; prédicat
`paquets-lies.licences.json`, journal `paquets-lies.log`. Sans `--lies`, rien ne change : les bancs `deb`, `modules`, `stdlib` et `noms`
rejoués sur le nouveau code rendent les mêmes lignes (seul l'en-tête change, empreintes des scripts).

**Règle.** Un paragraphe Files du copyright de Go est écarté de l'expression seulement si chacun de ses motifs est probant contre :
`debian/` (empaquetage), `src/cmd/` (cmd), `/testdata/`, ou paquet `src/<pq>` absent du binaire (« \0<pq>. ») dont la source dans le
paquet (`./usr/share/go-1.24/src/<pq>/`) a au moins une fonction à corps dans un `.go` hors `_test.go`, sans `//go:build` ni suffixe
d'OS ou d'architecture. Tout le reste est gardé : joker, motif hors `src/`, paquet présent, absence non probante (paquet sans fonction,
fonctions seulement sous contrainte de build, paquet absent de la source). Un défaut DEP-5 reste un défaut dans un paragraphe écarté.
Chaque paragraphe écarté est journalisé avec tous ses motifs ; chaque paragraphe gardé avec les motifs qui le gardent. Aucun paquet
indexé dans la source : refus. Le classement des motifs est une seule fonction (`classer`), partagée avec l'étude `noms`.

**Ce que c'est.** Une lecture du binaire par le projet, pas une règle de Debian : le copyright décrit le paquet source. Le prédicat ne
porte que l'expression ; la liste des paragraphes écartés est dans le journal archivé, pas dans le prédicat.

**Limites.** Présence au paquet, pas au fichier (un paragraphe gardé peut ne couvrir que des fichiers d'une autre architecture : `X11`).
Fonction à corps cherchée par une ligne `func … {` : une fonction intégrée partout n'a pas de symbole, mais son paquet en a d'autres
s'il en a une à corps non intégrée ; le cas d'un paquet dont toutes les fonctions sont intégrées reste possible et n'est pas mesuré.

**Banc hors réseau** [`paquets-lies-essai-local.sh`](paquets-lies-essai-local.sh) (lancé sans accord nommé, comme les précédents ;
8 cas, 8 OK, [journal](paquets-lies-essai-local.log)) : paquet absent avec fonction écarté (code 0) ; même deb par `stdlib` sans la règle
refusé ; paquet présent gardé ; paquet sans fonction et paquet à fonction seulement `_arm64` gardés (« absence non probante ») ; `cmd` et
`debian/` écartés ; défaut DEP-5 dans un paragraphe écarté refusé ; source sans paquet refusée.

**Prédictions** (classement de `noms` : paragraphes 2, 3, 8 et 9 liés ; 4 à 7 et 10 à 15 non liés) :
- L1 : `écartés : 10 sur 14 paragraphe(s) Files` (4, 5, 6, 7, 10, 11, 12, 13, 14, 15) ; gardés : 2, 3, 8, 9. Confiance moyenne : l'absence
  probante de `debug/elf` (`FreeBSD`) et `image/jpeg` (`MPEG`) n'est pas mesurée sur la vraie source ; si l'une est non probante, son
  paragraphe est gardé et L3 tombe.
- L2 : traductions `Go` -> `BSD-3-Clause` et `X11` -> `MIT` appliquées (preuves `6ce83989…` et `75fce626…`, revues inscrites).
- L3 : `pkg:deb/debian/golang-1.24-src@1.24.4-1?arch=all : BSD-3-Clause AND MIT AND BSD-3-Clause AND BSD-3-Clause`.
- L4 : `licences.py` : 0 erreur, 0 NOASSERTION, 0 invalide, deux composants ; composant du deb inchangé
  (`Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)`) ; témoin refusé ; code 0 et ligne « fait » dans `chrono.tsv`.
- L5 : nombre de paquets indexés dans la source journalisé, non prédit (strictement positif).

Lancement : sur accord nommé seulement, après la séquence de ce soir (`rebuild`, push, `vsa`).

*Note datée du 12/11/2026, écrite à 20:48:14 UTC* : relecture du conseiller après `fa31c7c`. **Trou corrigé** : en DEP-5, `*` traverse les `/`,
donc `src/<pq>/*` couvre aussi les sous-paquets ; `classer()` ne cherchait que « \0<pq>. ». Avec `--lies` seulement (l'étude `noms` ne
change pas), un motif dont le dernier élément contient `*` est gardé si « \0<pq>/ » est dans le binaire. **L1 n'est pas touchée** : dans
[`paquets-stdlib.log`](paquets-stdlib.log), les motifs de `FreeBSD` (`src/debug/elf/elf.go`, `src/cmd/link/internal/ld/elf.go`) et de `MPEG`
(`src/image/jpeg/idct.go`) nomment des fichiers ; les autres paragraphes non liés sont `cmd`, `testdata` ou `debian/`. Banc complété :
11 cas, 11 OK (sous-paquet présent sous un parent absent : gardé ; motif `cmd` et fichier d'un paquet présent, forme du paragraphe `X11` :
gardé ; paragraphe écarté et traduction appliquée ensemble, forme du vrai passage : code 0) ; les quatre autres bancs rejoués, mêmes
lignes. **À dire au propriétaire** : le prédicat de `lies` porte, sous le purl du paquet entier, une expression filtrée ; rien dans le
prédicat ne le marque (le journal seul le dit). La question nommée de `lies` citera le SHA final de `paquets.sh`.

## Résultats de `lies` : 12/11/2026, 21:21:38 UTC, fin 21:21:42 UTC (`chrono.tsv`), code 0

Accord : « Oui, lance lies » à « Je lance lies ? », après `vsa` (`3341a7f`). `paquets.sh` à `fa31c7c`, `paquets.py` à `a821111`.
Journal : [`paquets-lies.log`](paquets-lies.log) ; prédicat : [`paquets-lies.licences.json`](paquets-lies.licences.json).

| # | Résultat | Mesure |
|---|---|---|
| L1 | **Tenue** | `écartés : 10 sur 14 paragraphe(s) Files` : 4, 5, 6 (testdata), 7 (`FreeBSD` : `debug/elf : 0, absence probante` et cmd), 10 (`MPEG` : `image/jpeg : 0, absence probante`), 11 (testdata), 12, 13, 14 (cmd), 15 (empaquetage) ; gardés : 2 (joker), 3 (`X11` : 9 motifs de `src/runtime/` sur 76, runtime 1909), 8 et 9 (math 14) |
| L2 | **Tenue** | `traduction Go -> BSD-3-Clause : appliquée` (`6ce83989…`) ; `traduction X11 -> MIT : appliquée` (`75fce626…`) |
| L3 | **Tenue** | `pkg:deb/debian/golang-1.24-src@1.24.4-1?arch=all : BSD-3-Clause AND MIT AND BSD-3-Clause AND BSD-3-Clause` |
| L4 | **Tenue** | `licences.py : code 0 ; liste SPDX 3.27.0 ; erreurs 0, avertissements 0, NOASSERTION 0, invalides 0`, deux composants `ok` ; deb inchangé (`Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)`) ; témoin refusé ; code 0, ligne « fait » |
| L5 | **Tenue** | `960 paquet(s) dans la source, 789 à absence probante possible` |

**Conséquence** : la bibliothèque standard de go1.24.4 compilée dans `sample-app` est déclarable : `BSD-3-Clause AND MIT`, conforme à la
politique, sous la règle des paragraphes non liés (lecture du binaire par le projet, pas une règle de Debian). **Restent au propriétaire** :
le prédicat porte cette expression filtrée sous le purl du paquet entier sans le marquer (seul le journal le dit) ; le paragraphe `X11` est
gardé par des fichiers de `src/runtime/` d'autres architectures (`memmove_386.s`…), car le lien se décide au paquet, pas au fichier.
Suite prévue : axes 1 et 2 (Static-Built-Using, notice de Go), après S5b.

*Note du 14/11/2026, 21:24:55 UTC (rien n'est réécrit)* : deux phrases de ce fichier se précisent par mesure. « `memmove_amd64.s` l'est sans
doute […], mais ce n'est pas mesuré fichier par fichier » (l. 371) : **mesuré**, `runtime/memmove_amd64.s` est dans la table des lignes
du binaire ([journal](x11-fichiers.log), [script](x11-fichiers.sh) ; banc lancé le 14/11/2026 de 21:24:32 à 21:24:33 UTC (`chrono.tsv`), code 0, sur « Oui, dépose-la » à « Je dépose la note X11 de la 13a ? » ; décision « Après S5b » du 12/11/2026 (21:56:54 UTC)). « le paragraphe `X11` est gardé par des fichiers de
`src/runtime/` d'autres architectures » (l. 466) : **inexact**, il est gardé par `memmove_amd64.s`, code amd64 lié ; les huit autres
motifs sont absents du binaire, témoins tenus. Aucune prédiction L1 à L5 ne change.

## Bascule de M5 : lecture de `Static-Built-Using` (préparée à sec le 14/11/2026, « Oui, prépare-la », écrit à 21:29:25 UTC), NON LANCÉE

M5 (prédiction et résultat ci-dessus) ne se réécrit pas : la bascule prend le préfixe `B`, libre dans ce fichier (M, S, N, P, T, L
pris). Brouillon du 12/11/2026 (hors dépôt, décision « Oui, je retiens » des axes 1 et 2, 21:43:45 UTC) déposé après S5b, comme prévu.

**Changement de [`paquets.py`](../paquets.py)** (`modules`, sha256 `0e49bbf9…` ; le diff de 49 lignes du brouillon, appliqué au fichier
de a821111 dont l'empreinte a été contrôlée, plus un paragraphe de description) : `modules` lit `Static-Built-Using` du `control`.
Champ absent : sortie inchangée. Champ présent : il doit avoir exactement une entrée `golang-X.Y (= X.Y.Z-révision)` dont `X.Y` et
`X.Y.Z` sont ceux de la version de Go lue dans les informations de build du binaire ; sinon KO, code 1. La ligne ÉCART de la
bibliothèque standard reste un ÉCART (sa déclarabilité relève de `stdlib` et `lies`, pas de `modules`) ; avec le champ, elle dit
« hors des paragraphes Files du copyright » et si l'en-tête du copyright porte un `Comment` (présence seule).

**Banc hors réseau** ([`paquets-m5-essai-local.sh`](paquets-m5-essai-local.sh), NON LANCÉ) : programme Go sans dépendance compilé
par le Go de mise (go1.24.7 relu à 21:29:25 UTC), debs synthétiques, vrais paquets non lus ; neuf contrôles : sans champ (code 0,
ÉCART d'avant) et sortie identique à celle du `paquets.py` de a821111 ; champ juste avec `Comment` (OK, ÉCART « présent ») ; sans
`Comment` (OK, « absent ») ; version amont fausse, autre paquet source, deux entrées, opérateur `>=` (KO, code 1) ; révision fausse
(OK : la limite ci-dessous, rendue visible). Il remplace le banc du brouillon (12/11, 21:50:23 UTC), qui lisait le deb de S3 et un
copyright du cache.

| Id | Prédiction | Confiance |
|---|---|---|
| B1 | `paquets.sh modules` sur le vrai deb 1.0.0-1 (0b489d43, sans le champ) : code 0, `paquets-modules.log` identique à celui de git hors de la ligne d'en-tête (heure) et de la ligne `paquets.py : <sha256>` ; témoin toujours refusé | Haute : mesuré à sec le 12/11 à 22:06:34 UTC sur le vrai deb, copie basculée et dépôt, sorties identiques ; depuis, seule la description du fichier a changé |
| B2 | Deb 1.0.0-2 de la cascade : `control : Static-Built-Using golang-1.24 (= 1.24.4-1)` et ligne OK « paquet source et version amont égaux à go1.24.4 du buildinfo », code 0 | Moyenne : banc E du 12/11 (deb rebâti hors sbuild dans le chroot de S2), pas le deb de la cascade ; **jugée à l'étape 5 (révision), pas par ce dépôt** |
| B3 | Deb 1.0.0-2 de la cascade : ÉCART `… hors des paragraphes Files du copyright ; Comment d'en-tête présent, contenu non contrôlé ; Static-Built-Using golang-1.24 (= 1.24.4-1)` | Haute pour la forme (banc E) ; « présent » suppose la notice de Go en `Comment:` (décision 2) ; **jugée à l'étape 5** |
| B4 | Banc : version amont fausse, autre paquet source, deux entrées, opérateur `>=` : KO, code 1, au motif attendu | Haute : banc du brouillon, quatre cas KO sur d'autres debs |
| B5 | Banc : sans `Comment` d'en-tête : OK, ÉCART « Comment d'en-tête absent » ; champ juste avec `Comment` : OK, ÉCART « présent » | Haute : banc du brouillon |
| B6 | Banc : sans champ, code 0, sortie identique au caractère près à celle du `paquets.py` de a821111 | Haute : le chemin sans champ ne change que par des lignes conditionnelles |
| B7 | Banc : révision fausse (`= X.Y.Z-99`) : OK, code 0 (la limite, pas un défaut du banc) | Haute : l'expression ne compare que `X.Y` et `X.Y.Z` |
| B8 | [`paquets-modules-essai-local.sh`](paquets-modules-essai-local.sh) rejoué : six cas tenus comme dans son journal | Haute : ses debs n'ont pas le champ |

**Ce que la bascule ne mesure pas**
- **La révision Debian** : seule la version amont est comparée aux informations de build ; `golang-1.24 (= 1.24.4-99)` sort OK (B7).
  Une référence existe (`SRC_BI="golang-1.24-src (= 1.24.4-1)"` dans [`paquets.sh`](../paquets.sh), buildinfo de S3) ; un contrôle
  dans `paquets.sh` ou `stdlib` n'est pas esquissé : décision du propriétaire.
- **Le contenu du `Comment:`** : présence seule, pas les paragraphes 2, 3, 8 et 9 du copyright de golang-1.24-src.
- **Le champ `Built-Using`** : toujours lu et dit « absent » ; non visé par la décision 1.

**Ordre des lancements, chacun sur accord nommé** : le banc de la bascule (B4 à B7), puis le banc de `modules` rejoué (B8), puis
`paquets.sh modules` sur le vrai deb (B1, qui réécrit `paquets-modules.log`). B2 et B3 attendent la révision 1.0.0-2.

**Estimation** : comprise dans la projection d'`apres-s5b.md` (hors dépôt, 0,05 à 0,1 pw pour la note X11, la bascule et la part 13a
de la révision) ; seuil de la 13a : 0,4 pw pour une estimation de 0,2 pw.

*Note du 14/11/2026, 21:31:25 UTC (relecture du conseiller ; rien n'est réécrit, NON LANCÉE)* :
1. **Dix contrôles, pas neuf** (section ci-dessus et message de 0c1c88c) : huit appels `essai`, la comparaison avec le `paquets.py`
   de a821111 et la ligne ÉCART « présent » du cas `juste`. **Critère de jugement du banc** : dix lignes `OK` en colonne 0 et aucune
   ligne `KO` en colonne 0 ; les `KO` indentés des cas négatifs sont attendus ; le script finit en code 0 quoi qu'il arrive, son code
   ne juge rien.
2. **B8** : le journal de `paquets-modules-essai-local.sh` compte six cas (`m-chi-depot`, `m-nominal`, `m-sans-dep`, `m-orpheline`,
   `m-script`, `m-double`) et trois concordances avec `go version -m` : neuf lignes `OK`, toutes attendues de nouveau.
3. **« go1.24.7 relu à 21:29:25 UTC »** mêle deux commandes : `go version` a été lu par une commande antérieure, sans heure relevée ;
   21:29:25 est l'heure de la commande d'écriture. L'en-tête du banc fera foi au lancement.
4. **Consommateurs** : `git grep` de `paquets.py`, `paquets.sh` et de l'ancienne empreinte `8d4bb025` hors de la 13a (hors `.md` et
   `.log`) : aucun résultat ; aucun épinglage de `paquets.py` dans la 06, la 08, `rejeu.sh` ni les politiques.

## Résultats du banc de la bascule de M5 : 14/11/2026, de 21:32:22 à 21:32:28 UTC (`date -u`), code 0 (écrit à 21:32:46 UTC)

Accord : « Oui, lance-le » à « Je lance le banc de la bascule M5 ? » ; HEAD = origin = 0445a55. Journal :
[`paquets-m5-essai-local.log`](paquets-m5-essai-local.log) (en-tête : `paquets.py` `0e49bbf9…`, celui d'avant `8d4bb025…`, go1.24.7).
**Critère tenu : dix lignes `OK` en colonne 0, aucune ligne `KO` en colonne 0** ; aucun fichier de la 13a touché ; dossier de travail effacé.

| Id | Résultat |
|---|---|
| B4 | **Tenue.** Version amont fausse (`golang-1.24 (= 1.24.8-1)`) et autre paquet source (`golang-1.25 (= 1.24.7-1)`) : KO « ne correspond pas à go1.24.7 du buildinfo », code 1 ; deux entrées et opérateur `>=` : KO « forme attendue », code 1 |
| B5 | **Tenue.** Champ juste avec `Comment` : OK, ÉCART « Comment d'en-tête présent » ; sans `Comment` : OK, ÉCART « Comment d'en-tête absent » |
| B6 | **Tenue.** Sans champ : code 0, ÉCART d'avant (« hors du copyright ; Built-Using absent ») ; sortie identique à celle du `paquets.py` de a821111 (`cmp`) |
| B7 | **Tenue.** Révision fausse (`= 1.24.7-99`) : OK, code 0 : la limite est visible |

Restent : B8 (banc de `modules` rejoué), B1 (`paquets.sh modules` sur le vrai deb), chacun sur accord nommé ; B2 et B3 avec la
révision 1.0.0-2. Ce banc porte sur go1.24.7 de mise, pas sur le go1.24.4 du deb.

## Résultat de B8 : banc de `modules` rejoué le 14/11/2026, de 21:33:31 à 21:33:38 UTC (`date -u`), code 0 (écrit à 21:33:54 UTC)

Accord : « Oui, lance-le » à « Je lance le banc de modules rejoué (B8) ? » ; HEAD = origin = 4a86777. **B8 tenue** : neuf lignes `OK`
en colonne 0 (six cas et trois concordances avec `go version -m`), aucune ligne `KO` en colonne 0. Le journal
[`paquets-modules-essai-local.log`](paquets-modules-essai-local.log) est réécrit ; `git diff` contre 4a86777 : **une seule ligne
change, l'en-tête** (heure et `paquets.py` `0e49bbf9…` au lieu de `8d4bb025…`) ; tout le reste est identique au passage du
12/11/2026 (20:47:32 UTC), qui reste lisible dans git. Reste B1 (`paquets.sh modules` sur le vrai deb), sur accord nommé.

## Résultat de B1 : `paquets.sh modules` sur le vrai deb, 14/11/2026, de 21:34:42 à 21:34:44 UTC (`chrono.tsv`), code 0 (écrit à 21:35:00 UTC)

Accord : « Oui, lance-le » à « Je lance paquets.sh modules sur le vrai deb (B1) ? » ; HEAD = origin = dea7057. **B1 tenue** : deb
`0b489d43…` épinglé et retrouvé ; [`paquets-modules.log`](paquets-modules.log) réécrit ; `git diff` contre dea7057 : **deux lignes
changent, l'en-tête** (heure) **et `paquets.py :`** (`0e49bbf9…` au lieu de `18aca8d6…`, empreinte du passage du 12/11 à 19:53:09 UTC,
antérieure aux étapes `stdlib`, `noms` et `lies`) ; tout le reste est identique, dont `control : Built-Using absent`, la ligne ÉCART
de la bibliothèque standard et le témoin refusé. `chrono.tsv` : deux lignes ajoutées.

**Bascule de M5 : B1 et B4 à B8 tenues** ; le deb 1.0.0-1, sans `Static-Built-Using`, sort comme avant. B2 et B3 se jugeront sur le deb
de la révision 1.0.0-2 (étape 5 d'`apres-s5b.md`, après recompte du consommé de la 06 pour la règle des 2×).

*Note du 14/11/2026, 22:17:33 UTC* : `paquets.sh deb modules` à 408b226, de 22:16:56 à 22:16:59 UTC (`date -u` autour du lanceur), code 0, sur le deb 3c6e6a29 (sha256 épinglé, OK), cascade de la révision 1.0.0-2 de la 06 :
**B2 tenue** (`control : Static-Built-Using golang-1.24 (= 1.24.4-1)` et ligne OK du contrôle croisé, code 0) ; **B3 tenue** (ÉCART
« … Comment d'en-tête présent, contenu non contrôlé ; Static-Built-Using golang-1.24 (= 1.24.4-1) »). **Bascule de M5 : B1 à B8
tenues.** Étape `deb` : expression inchangée, 0 erreur (U8 de la 06).

*Note du 14/11/2026, 22:30:26 UTC* : le « code 0 » de la note de 22:16:59 (et du message de badc113) n'a pas été mesuré : erreur
d'instrument de l'assistant (`$?` lu après une substitution `$(date …)`). Les deux étapes ont fini : lignes « 13a paquets deb fait » et
« 13a paquets modules fait » de `chrono.tsv`, écrites par `paquets.sh` (l. 226) après une étape réussie. B2, B3 et U8 restent tenues.

*Note du 14/11/2026, 22:53:08 UTC* : `paquets.sh deb modules` à c279dd2, de 22:52:47 à 22:52:50 UTC, code 0 relevé juste après la commande, sur le deb f66bbeb2 (option 1 de la 06 : seule la date du copyright dans le deb change) : B2 et B3 tenues de
nouveau, journaux identiques hors des en-têtes, de l'empreinte et de la taille du deb.


## Go amont (brique 07d, étape 8) : étapes `deb_amont`, `modules_amont`, `stdlib_amont` (préparées à sec, note de 2026-11-27T10:25:48Z), NON LANCÉES

Préfixe `A`, libre dans ce fichier. Travail de dépôt, sur l'hôte seul et sans réseau : la carte de la 07d n'y attache aucun accord. Aucun
prédicat `licences/v1` n'est publié dans Zot (`releve-zot.sh`). Les journaux et prédicats du deb `f66bbeb2` (VEX et VSA toujours publiés)
ne sont **pas réécrits** : les étapes neuves ont leurs fichiers (`paquets-<étape>.log`, `paquets-<étape>.licences.json`).

**Changements**
- [`paquets.py`](../paquets.py) (sha256 `ca7e72607767b62a…`) : mode `amont` (deb, archive officielle de Go, table revue). La version de Go du binaire doit
  être la première ligne de `go/VERSION`. La table est liée à la version et au sha256 de l'archive. Une entrée n'est appliquée que si son
  texte a le sha256 de la table et si elle porte une revue ; sinon le composant de Go est `NOASSERTION`. Lien au binaire par chaîne, avec
  les témoins `runtime/asm_amd64.s` présent et `runtime/asm_arm.s` absent (méthode de `x11-fichiers.py`). Second composant :
  `pkg:generic/go@1.26.11?checksum=sha256:9849f4e0…`. Constat, qui n'est pas un refus : les blocs « Texte de la licence Go » et « Texte de
  la licence X11 » du `Comment:` du deb sont comparés, en mots normalisés, aux textes de l'archive.
- [`traductions-go-amont.json`](../traductions-go-amont.json) (sha256 `7aa8a77cea0b0ed3…`) : trois entrées, **aucune revue** (`revue: null`) :
  - `go/LICENSE` → `BSD-3-Clause` ;
  - `go/PATENTS` hors de l'expression ;
  - en-tête de `go/src/runtime/memmove_amd64.s` → `MIT`, seulement s'il est lié.
  Le MIT vient de `lies`, qui donnait `BSD-3-Clause AND MIT`, et de `x11-fichiers.log`. Avec la `LICENSE` seule, l'expression
  reculerait.
- [`paquets.sh`](../paquets.sh) :
  - `deb_amont` et `modules_amont` sont les étapes `deb` et `modules` inchangées, lancées dans un sous-shell sur le deb 1.0.0-3. Pour
    `deb_amont`, le copyright de référence est celui du correctif de la 07d.
  - `stdlib_amont` : sha256 du deb et de l'archive épinglés ; archive recoupée avec `builder-sbuild.signee.yaml` et avec le `Comment:` ;
    témoin : le deb donné à la place de l'archive.
  - `etape_deb` prend trois paramètres (`ETIQ`, `REF_CR`, `PRED`) dont les défauts sont les anciennes valeurs.
  - `rm -rf` est remplacé par `effacer_t` (`find -delete`).
- Banc : [`paquets-amont-essai-local.sh`](paquets-amont-essai-local.sh), hors réseau. Il utilise des archives synthétiques bâties avec les vrais
  textes de l'archive et des tables marquées « banc », ce qui n'est pas une revue.

| Id | Prédiction | Confiance |
|---|---|---|
| A1 | Banc : 17 cas, 0 écart. Cas OK : nominal (`BSD-3-Clause AND MIT`). Cas qui donnent `NOASSERTION` : sans revue (3 entrées non appliquées), `LICENSE` modifiée, notice modifiée. Lien absent : `BSD-3-Clause` seul. Cas refusés, au motif attendu : `VERSION` go1.26.10, lien symbolique, membre absent, membre hors de `go/`, doublon, deb à la place de l'archive, ancien deb go1.24.4, table d'une autre archive, entrée illisible. licences.py : nominal et lien absent à 0 erreur ; sans revue refusé (NOASSERTION 1) | Moyenne : premier passage d'un code neuf |
| A2 | `deb_amont` : code 0 ; deb `7d39e428…` épinglé ; copyright identique à celui du correctif (`a0e4673e…`, lu le 27/11) ; `pkg:deb/debian/sample-app@1.0.0-3?arch=amd64 : Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)` ; 0 erreur ; quatre témoins refusés | Haute : mêmes paragraphes `Files` qu'en 1.0.0-2 ; seul l'en-tête `Comment:` change |
| A3 | `modules_amont` (M5 sans contrôle croisé, mesuré) : code 0 ; `control : Built-Using absent` et **aucune** ligne `Static-Built-Using` ; `go : go1.26.11` ; une dépendance, chi v5.2.3, OK ; ÉCART de la bibliothèque standard par le chemin sans champ (« … hors du copyright ; Built-Using absent ») ; témoin refusé (paragraphe de chi retiré une fois) | Haute : chemin sans champ tenu par B1 et B6 ; le paragraphe de chi est suivi d'une ligne vide |
| A4 | `stdlib_amont`, premier passage : contrôles préalables OK, témoin refusé, `paquets.py amont` code 0. Les 3 entrées sont « non revue », d'où `NOASSERTION`, licences.py code 1 et un bilan KO (code 1, ligne « fait » absente de `chrono.tsv`). Mesures archivées pour la revue : sha256 de `LICENSE` `911f8f57…`, de `PATENTS` `96f408bf…` et de l'en-tête `5df7642a…` égaux à la table ; écarts en mots avec BSD-3-Clause et MIT de SPDX ; `memmove_amd64.s` présent dans le binaire. **Constat attendu** : au moins un écart entre le bloc Go du `Comment:` et `LICENSE` + `PATENTS` (« Google Inc. » contre « Google LLC » lus le 27/11) | Haute pour le KO, voulu tant que rien n'est revu ; moyenne pour le détail des écarts |

**Ce que ces étapes ne mesurent pas**
- La table est une **liste fermée** : les notices déjà relevées par la 13a. Une notice sous une autre licence, apparue dans les sources liées
  depuis 1.24, n'est pas cherchée (aucun lecteur d'en-têtes n'est écrit : hors de la carte).
- Les notices 8 et 9 (Moshier, Sun) ne sont pas dans la table : Debian les rangeait sous `License: Go`, ce qui donne la même expression.
- La révision Debian et le contenu du `Comment:` restent non contrôlés par `modules` (B7).

**Ordre** : banc (A1) ; s'il ne montre aucun écart, `deb_amont modules_amont` (A2, A3), puis `stdlib_amont` (A4). Le passage qui doit
sortir conforme (`BSD-3-Clause AND MIT`, 0 erreur) suivra la revue des trois entrées par le propriétaire, en `-2`.

## Résultats des étapes de Go amont, 27/11/2026 (écrit à 2026-11-27T10:27:26Z)

Banc lancé de 10:26:18Z à la fin de sa commande, code 0 ([journal](paquets-amont-essai-local.log)) ; `paquets.sh deb_amont modules_amont
stdlib_amont` de 10:26:34Z à 10:26:39Z (`date -u` autour du lanceur), code 1, celui de `stdlib_amont`, attendu ; HEAD `ac8aa561`, celui des
prédictions. Journaux : [`paquets-deb_amont.log`](paquets-deb_amont.log), [`paquets-modules_amont.log`](paquets-modules_amont.log),
[`paquets-stdlib_amont.log`](paquets-stdlib_amont.log) ; `chrono.tsv` : « fait » pour `deb_amont` et `modules_amont`, pas pour `stdlib_amont`.

| Id | Résultat |
|---|---|
| A1 | **Tenue.** 17 cas, 0 écart : nominal `BSD-3-Clause AND MIT` ; sans revue, `LICENSE` ou notice modifiée : entrées non appliquées (3, 1, 1) ; lien absent : `BSD-3-Clause` ; neuf refus aux motifs attendus ; licences.py : 0 erreur (nominal, lien absent), NOASSERTION 1 (sans revue) |
| A2 | **Tenue.** Code 0 ; deb `7d39e428…` ; copyright `a0e4673e…` identique au correctif ; `pkg:deb/debian/sample-app@1.0.0-3?arch=amd64 : Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)`, 0 erreur ; quatre témoins refusés |
| A3 | **Tenue.** Code 0 ; `control : Built-Using absent`, aucune ligne `Static-Built-Using` ; go1.26.11 ; chi v5.2.3 OK ; ÉCART de la bibliothèque standard par le chemin sans champ ; témoin refusé (paragraphe de chi retiré une fois). **M5 sans contrôle croisé : mesuré** |
| A4 | **Tenue.** Préalables OK (pipeline signée : 2 lignes ; `Comment:`) ; témoin refusé ; 3 entrées « non revue », `NOASSERTION`, licences.py code 1, bilan KO, comme prévu. sha256 des trois textes égaux à la table ; `memmove_amd64.s` présent dans le binaire |

**Mesures pour la revue** ([`paquets-stdlib_amont.log`](paquets-stdlib_amont.log), mots normalisés, pas la correspondance de SPDX)
- `go/LICENSE` contre BSD-3-Clause : 218 mots contre 221, ratio 0,961, 6 écarts. Ce sont les champs du modèle SPDX (« 2009 the go authors »
  au lieu de « c year owner », « google llc » au lieu de « the copyright holder », « owner » au lieu de « holder ») et la numérotation 1, 2,
  3 des conditions.
- En-tête de `memmove_amd64.s` contre MIT : 219 mots contre 170, ratio 0,848, 3 écarts, tous au début : la provenance d'Inferno et les
  lignes de copyright au lieu de « MIT License Copyright (c) year holders ». Le texte d'autorisation est identique.
- `go/PATENTS` : pas de candidat SPDX ; hors de l'expression.

**Constat sur le deb en service** (pas un refus, rien corrigé) : le `Comment:` du copyright du deb `7d39e428` dit que le texte de la licence
est « repris du fichier LICENSE de l'archive ». La mesure le contredit : bloc « Texte de la licence Go » contre `LICENSE` + `PATENTS` :
356 mots contre 420, ratio 0,874, 15 écarts. Le bloc garde « All rights reserved » et « Google Inc. » (l'archive dit « Google LLC »), et
la clause de brevets du texte de Debian (« Subject to the terms and conditions of this License… »), pas l'« Additional IP Rights Grant »
de `PATENTS`. Le bloc X11 a le même texte d'autorisation que l'en-tête de `memmove_amd64.s` : seul écart, la provenance d'Inferno.

## A5 : ayants droit des notices du `Comment:` dans les sources de go1.26.11 (prédiction, note de 2026-11-27T10:30:28Z), NON LANCÉE

Sur avis du conseiller. [`notices-go-amont.sh`](../../07d-deb-go126/notices-go-amont.sh) (07d) cherche hors réseau, dans `go/src` de
l'archive (hors `testdata` et `_test.go`), chaque ayant droit des notices 2, 3, 8 et 9, puis le chemin de chaque fichier trouvé dans le
binaire du deb 1.0.0-3. Journal : `poc/bricks/07d-deb-go126/resultats/notices-go-amont.log`.

| Id | Prédiction | Confiance |
|---|---|---|
| A5 | 4 cas, 0 écart (empreintes, deux témoins). Notice 3 : Lucent et Vita Nuova Holdings dans des `runtime/memmove_*.s`, dont `memmove_amd64.s` lié ; Russ Cox, Bruce Ellis et Forsyth dans `cmd/` seulement, non liés ; « Vita Nuova Limited » est peut-être absent des sources. Notices 8 (Moshier) et 9 (Sun) : des fichiers de `math`, dont certains liés | Moyenne : relevé de Debian sur 1.24, non relu sur 1.26.11 ; seul l'en-tête de `memmove_amd64.s` a été lu |

Correction de la note des résultats (rien n'est réécrit) : « seul écart, la provenance d'Inferno » sous-décrit l'insertion du bloc X11.
Le bloc compte 163 mots, l'en-tête 219 : l'écart couvre la provenance d'Inferno **et** les lignes de copyright (l'affichage coupe à
70 caractères).

## Résultat de A5 (écrit à 2026-11-27T10:31:23Z)

Lancé à 10:30:30Z (en-tête), HEAD `32ba3e4a`, celui de la prédiction ;
[journal](../../07d-deb-go126/resultats/notices-go-amont.log) : 4 cas, 0 écart. 5 739 fichiers de `go/src` lus (hors `testdata` et `_test.go`).

| Ayant droit (notice) | Fichiers | Hors de `cmd/` | Liés au binaire |
|---|---|---|---|
| Lucent Technologies Inc (3) | 78 | 9 (`runtime/memmove_*.s`, `memclr_arm.s`, `vlop_*.s`, `vlrt.go`) | 1 : `runtime/memmove_amd64.s` |
| Vita Nuova Holdings Limited (3) | 78 | 9 | 1 : `runtime/memmove_amd64.s` |
| Vita Nuova Limited, Bruce Ellis, Forsyth (3) | 69 chacun | 0 | 0 |
| Russ Cox (3) | 4 | 2 | 0 |
| Stephen L. Moshier (8) | 12 (`math`, `math/cmplx`) | 12 | 0 |
| Sun Microsystems (9) | 15 (`math`) | 15 | 1 : `math/log.go` |

**A5 : en partie tenue.** Notice 3 : tenue, sauf deux points : « Vita Nuova Limited » est présent (dans `cmd/` seulement), et Russ Cox
figure dans 2 fichiers hors de `cmd/`, non liés. Notices 8 et 9 : **fausse pour Moshier** (aucun fichier lié) ; tenue pour Sun
(`math/log.go` lié).

**Conséquences pour la revue** (lecture, rien n'est changé)
- La notice 3 du `Comment:` nomme quatre ayants droit (Vita Nuova Limited, Russ Cox, Bruce Ellis, Forsyth) qui ne figurent pas dans le
  seul fichier lié. La notice 8 (Moshier) ne couvre aucun fichier lié.
- `math/log.go`, lié, porte la notice de SunPro (« Permission to use, copy, modify, and distribute this software is freely granted,
  provided that this notice is preserved »). La table ne la porte pas. Debian la rangeait sous `License: Go` (paragraphe 9 de la 13a,
  gardé par `lies`), d'où `BSD-3-Clause` : même pratique que l'expression du 12/11. La liste SPDX 3.27.0 a un identifiant `SunPro`
  (fichier `details/SunPro.json` présent) ; `policy.json` ne le nomme pas.
- Limite de la méthode : un fichier est « lié » si son chemin figure dans la table des lignes du binaire (méthode de `x11-fichiers.py`).

## A6 : `stdlib_amont`, passage `-2` après la revue (prédiction, note de 2026-11-27T10:51:43Z), NON LANCÉ

Revue du propriétaire : « Je valide les trois » (message à 10:51:13Z), sur la question « Comment valides-tu la table
traductions-go-amont.json ? ». Elle est inscrite dans le champ `revue` des trois entrées (sha256 de la table `bdfac5dd…`) ; seul ce champ
change. Le premier passage est mis à l'abri par `git mv` dans `paquets-stdlib_amont-premier-passage.log` et
`paquets-stdlib_amont-premier-passage.licences.json` (précédent : `paquets-stdlib-premier-passage.*` du 12/11). Le passage `-2` écrit
`paquets-stdlib_amont.log` et `paquets-stdlib_amont.licences.json`.

| Id | Prédiction | Confiance |
|---|---|---|
| A6 | Code 0 ; préalables et témoin comme au premier passage ; trois entrées « appliquée » (`BSD-3-Clause`, hors de l'expression, `MIT`) ; « entrées non appliquées : 0 » ; `pkg:generic/go@1.26.11?checksum=sha256:9849f4e0… : BSD-3-Clause AND MIT` ; licences.py code 0, 0 erreur, 0 NOASSERTION, 0 invalide, deux composants ; ligne « fait » dans `chrono.tsv` ; constat du `Comment:` inchangé (15 et 1 écarts) | Haute : cas nominal du banc (A1) sur les mêmes textes ; seul le champ `revue` change |

Réserves de la revue : la table est une liste fermée ; `math/log.go` (notice SunPro, lié) reste sous `BSD-3-Clause`, comme la pratique du
12/11.

## Résultat de A6 (écrit à 2026-11-27T10:52:17Z)

`paquets.sh stdlib_amont` de 10:51:53Z à 10:51:57Z (`date -u` autour du lanceur, lignes de `chrono.tsv`), code 0, HEAD `33cc0ad2`, celui
de la prédiction ; [journal](paquets-stdlib_amont.log), [prédicat](paquets-stdlib_amont.licences.json). **A6 tenue** :
- préalables OK et témoin refusé ;
- trois entrées appliquées, aucune non appliquée ;
- `pkg:generic/go@1.26.11?checksum=sha256:9849f4e0… : BSD-3-Clause AND MIT`, la même expression que `lies` sur go1.24.4 ;
- licences.py : code 0, 0 erreur, 0 NOASSERTION, 0 invalide, deux composants ;
- ligne « fait » dans `chrono.tsv` ;
- constat du `Comment:` inchangé (15 et 1 écarts).

**Étape `stdlib` de la 13a pour Go amont : faite**, avec deux réserves : la table est une liste fermée, et `math/log.go` (SunPro) reste
sous `BSD-3-Clause`.

## A7 : forme « bloc », entrées fiat-crypto et SunPro, politique (préparé à sec, note de 2026-11-27T11:42:59Z), banc NON LANCÉ

Décision du propriétaire « Ajouter les deux », verbatim (07d, `revision-4-predictions.md`), sur la question « Que faire des licences
fiat-crypto et SunPro, liées au binaire ? ». Elle rouvre « Je valide les trois » pour `math/log.go`.
- [`paquets.py`](../paquets.py) (sha256 `beb692d4d552a6cd…`) : forme « bloc ». C'est un bloc de commentaire, de la ligne `debut` (unique) à la
  première ligne `fin` qui suit, préfixe `//` et blancs retirés ; refus si un repère manque ou si le début est répété.
- [`traductions-go-amont.json`](../traductions-go-amont.json) (sha256 `8006996f6ff7be0e…`) : deux entrées neuves, **non revues** :
  - le bloc fiat-crypto de `crypto/internal/fips140/edwards25519/scalar.go` → `BSD-1-Clause` (sha256 `ed002e27…`, 22 lignes) ;
  - le bloc SunPro de `math/log.go` → `SunPro` (sha256 `c274c377…`, 6 lignes).
  Les deux ne valent que liés au binaire.
- [`policy.json`](../policy.json) (sha256 `7406e4807b46c77e…`) : `BSD-1-Clause` et `SunPro` ajoutés à `allow`, version `2026-11-27`.
- Banc : 4 cas de bloc ajoutés, attendus ajustés aux cinq entrées. Journal neuf `paquets-amont-essai-local-2.log`.

| Id | Prédiction | Confiance |
|---|---|---|
| A7 | Banc : 21 cas, 0 écart. Nominal : `BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro`. Sans revue : 5 entrées non appliquées. Lien absent : `BSD-3-Clause AND BSD-1-Clause AND SunPro`. Cas de bloc : début absent, début répété (2 lignes), fin absente : refusés ; bloc modifié : 1 entrée non appliquée. licences.py : nominal et lien absent à 0 erreur (les deux identifiants sont dans `allow`). Comparaisons du cas nominal : fiat-crypto contre BSD-1-Clause avec quelques écarts (phrase d'introduction, noms des auteurs, « Berkeley Software Design, Inc. » contre « the copyright holders ») ; SunPro contre SunPro, écarts au plus sur la casse et les champs du modèle | Moyenne : code neuf, textes SPDX non relus mot à mot |

**Banc `-2` raté (note de 2026-11-27T11:43:27Z)** : lancé à 11:43:03Z, HEAD `3e94e99e`, [journal](paquets-amont-essai-local-2.log) : 21 cas, 12 écarts.
Tous les cas qui atteignent la lecture des entrées sortent en `UnboundLocalError`. Cause, dans mon code : `amont()` affecte plus loin
une variable locale `bloc` (constat du `Comment:`), qui masque la fonction `bloc()`. Les 9 cas refusés avant la lecture des entrées
sont tenus. Correction : la variable devient `blc` (trois lignes, `paquets.py` sha256 `1e1ce30efac7ded7…`) ; rien d'autre ne change. Relance en
`-3`, même prédiction A7.

## Résultat de A7, banc `-3` (écrit à 2026-11-27T11:44:21Z)

Lancé à 11:43:28Z, HEAD `99a79a04`, [journal](paquets-amont-essai-local-3.log) : **A7 tenue, 21 cas, 0 écart**. Comparaisons du cas
nominal (vrais textes) :
- fiat-crypto contre BSD-1-Clause : 173 mots contre 163, ratio 0,905, 4 écarts. Ce sont la phrase d'introduction (« fiat-crypto code
  comes under the following license », hors du texte de licence) et trois écarts qui tombent sur des variables du modèle SPDX
  (`copyright`, `copyrightHolderAsIs`, `copyrightHolderLiability` de `standardLicenseTemplate`, lu).
- SunPro contre SunPro : 36 mots contre 36, ratio 0,972, 1 écart (« sunpro » au lieu de « sunsoft »). Le modèle SPDX l'accepte :
  variable `SunOrg`, `match="SunPro|SunSoft"` (lu). La prédiction « au plus sur la casse et les champs du modèle » est tenue.

## A8 : `stdlib_amont`, passage `-3` (prédiction, note de 2026-11-27T11:44:21Z), NON LANCÉ

Revue inscrite dans les deux entrées neuves (« Ajouter les deux », table sha256 `1dd041f1e8575078…`). Le passage `-2` (avant ces entrées) est mis à
l'abri par `git mv` dans `paquets-stdlib_amont-2.log` et `paquets-stdlib_amont-2.licences.json`.

| Id | Prédiction | Confiance |
|---|---|---|
| A8 | Code 0 ; cinq entrées appliquées, aucune non appliquée ; `scalar.go` et `math/log.go` présents dans le binaire ; `pkg:generic/go@1.26.11?checksum=sha256:9849f4e0… : BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro` ; licences.py code 0, 0 erreur, deux composants ; « fait » dans `chrono.tsv` ; constat du `Comment:` du deb 1.0.0-3 inchangé (15 et 1 écarts) | Haute : cas nominal du banc `-3` sur les mêmes textes |

## Résultat de A8 (écrit à 2026-11-27T11:44:49Z)

`paquets.sh stdlib_amont` de 11:44:26Z à 11:44:29Z, code 0, HEAD `4a90a383`, [journal](paquets-stdlib_amont.log),
[prédicat](paquets-stdlib_amont.licences.json). **A8 tenue** :
- cinq entrées appliquées ; `scalar.go` et `math/log.go` présents dans le binaire ;
- `pkg:generic/go@1.26.11?checksum=sha256:9849f4e0… : BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro` ;
- licences.py : 0 erreur, deux composants ;
- « fait » dans `chrono.tsv` ; constat du `Comment:` inchangé.

Réserve restante : la notice de domaine public de `crypto/internal/fips140/aes/aes_generic.go` (R0b de la 07d) n'a pas d'identifiant
SPDX et n'entre pas dans l'expression ; elle ira dans le `Comment:` de la 1.0.0-4.
