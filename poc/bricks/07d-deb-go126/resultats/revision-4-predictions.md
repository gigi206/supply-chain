# 07d : révision 1.0.0-4 (copyright corrigé), carte et prédictions

## Décision (note de 2026-11-27T11:07:11Z)

Décision du propriétaire « Corriger en 1.0.0-4 », verbatim (message à 11:01:53Z), sur la question « Que faire du Comment: du deb
734e2abd, contredit par l'archive ? ». Les options étaient « Garder avec réserve » et « Corriger en 1.0.0-4 ». La question précisait
le prix : un nouveau digest, et l'étape 7 à refaire (OpenPGP, scan, VEX, relevé).

**Fenêtre du rejeu de la 10 (étape 9)** : elle s'ouvre 24 h après le `finishedOn` de la provenance signée du build (README de la 10,
« Fenêtre des 24 h »). Le rejeu portera sur le deb 1.0.0-4 : sa fenêtre repart donc de son build, pas de celui de `734e2abd`.

## Carte (à sec ; chaque pas a sa prédiction commitée avant le lancement)

| Pas | Contenu | Écrit dans | Accord |
|---|---|---|---|
| R0 | Balayage borné des notices des fichiers de go1.26.11 liés au binaire ([`notices-liees.sh`](../notices-liees.sh)) | journal | aucun (lecture) |
| R1 | `Comment:` **généré** depuis l'archive épinglée (égalité exacte, régénéré puis `cmp`), changelog 1.0.0-4 daté par `date -u`, `packaging/` et `correctif-go-amont.patch` synchrones | dépôt | **relecture du propriétaire** (texte entier) avant toute écriture dans Zot |
| R2 | Build sur l'hôte, `lintian-go.sh`, étapes `*_amont` de la 13a sur ce deb (constantes et fichiers neufs, `CR3` changé) ; digest du packaging prédit deux fois | hôte, dépôt | — |
| R3 | Artefact de packaging dans Zot | Zot | nommé |
| R4 | Fermeture `e47f8719` et `construire-deb` : inchangées, **mesuré** (digests relus), pas supposé | — | aucun (lecture) |
| R5 | Pipeline `sample-app-deb` re-rendue (packaging neuf), signée, bundle poussé ; liste revue de la porte (état de l'autre session vérifié avant) | Zot, cluster | nommés |
| R6 | PipelineRun, porte ; déclencheurs | cluster, Zot | nommés |
| R7 | OpenPGP : O4, `signes/**`, attestations de lien | Zot | nommés |
| R8 | CronJob de scan, `fraicheur-scan`, `entrees-scan`, scan | cluster | nommés |
| R9 | VEX chi neuf (brouillon relu, signature) | Zot | validation, nommé |
| R10 | `releve-zot.sh` (cas de `734e2abd` requalifiés : il reste dans Zot, troisième digest du deb au dénominateur des KPI, sans VSA), `dates-git.tsv`, pose, Grafana | dépôt, sc-stockage | pose : nommé |

Effort : estimation 16 h, seuil 32 h ; somme des tranches de la carte à 6 h 06 min 34 s avant ce pas (voir la carte des heures).

## R0 : prédiction (note de 2026-11-27T11:07:11Z), NON LANCÉE

| Id | Prédiction | Confiance |
|---|---|---|
| R0 | 5 cas, 0 écart : empreintes, et témoins `runtime/memmove_amd64.s` et `math/log.go` liés, `runtime/asm_arm.s` non lié. Fichiers liés avec une ligne hors de l'en-tête habituel : au moins `runtime/memmove_amd64.s` et `math/log.go`. D'autres sont possibles : assembleur de `crypto`, notices d'algorithmes, et aussi de simples mentions du mot « licence » dans le code, à trier à la main. Paquets de `vendor/` liés (`golang.org/x/…`), sans fichier LICENSE propre sous `go/src/vendor` | Faible : aucune lecture préalable au-delà des neuf noms d'A5 |

## R0 : résultat (écrit à 2026-11-27T11:08:21Z)

Lancé à 11:07:16Z (en-tête), HEAD `bf4e77dc`, celui de la prédiction ; [journal](notices-liees.log) : 5 cas, 0 écart. 5 451 fichiers
sources de `go/src` ; 701 chemins dans le binaire ; 160 paquets liés, dont 14 sous `vendor/` (`golang.org/x/crypto`, `net`, `sys`,
`text`). Tri à la main des 26 fichiers relevés :
- **23 sont des faux positifs** : le mot « permission » ou « (c) » dans le code ou la documentation (`bytes`, `os`, `io/fs`, `runtime`…),
  plus `chacha20/xor.go`, dont l'en-tête habituel a une coquille (« found src the LICENSE file »).
- **Trois notices** :
  - `runtime/memmove_amd64.s` (Inferno, MIT), dans la table ;
  - `math/log.go` (SunPro), hors de la table par la revue du 27/11 ;
  - **`crypto/internal/fips140/edwards25519/scalar.go` : notice de fiat-crypto, inédite**. « Copyright (c) 2015-2020 The fiat-crypto
    Authors. All rights reserved. », une seule condition (les sources gardent la notice), clause de garantie avec « Berkeley Software
    Design, Inc. ». C'est la forme du texte SPDX `BSD-1-Clause` (lu dans `details/BSD-1-Clause.json`, non comparé par script).
    `policy.json` ne la nomme pas : licences.py la classerait « unknown », donc en erreur.
- Les fichiers `LICENSE` et `PATENTS` de `go/src/vendor/golang.org/x/{crypto,net,sys,text}` ont les sha256 de `go/LICENSE` et `go/PATENTS`.

**R0 : en partie tenue.** Les empreintes, les témoins et les deux notices attendues sont là. Faux : `vendor/` a ses propres
`LICENSE`, identiques à celui de Go.

**Portée** : le copyright de Debian pour 1.24 n'avait pas de paragraphe fiat-crypto (journal `paquets-stdlib.log` de la 13a), donc
l'expression de `lies` (12/11) et celle de `stdlib_amont` (27/11) ne la déclarent pas non plus. Le `Comment:` de la 1.0.0-4 doit porter
sa notice. L'expression est un choix du propriétaire, car elle touche la table et la politique.

## Décision (note de 2026-11-27T11:39:15Z) : déclarer fiat-crypto et SunPro

Après l'avis du conseiller (relayé sur « que dit l'advisor ? », message à 11:32:06Z), décision du propriétaire « Ajouter les deux »,
verbatim (message à 11:38:19Z), sur la question « Que faire des licences fiat-crypto et SunPro, liées au binaire ? ». Les options étaient
« Ajouter les deux » (table et politique) et « Notices seules ». La décision rouvre « Je valide les trois » pour `math/log.go`.
Conséquences, à préparer à sec avant toute inscription :
- forme de texte neuve (bloc hors de l'en-tête) dans `paquets.py`, avec son banc ;
- comparaison des deux blocs aux textes SPDX `BSD-1-Clause` et `SunPro` ;
- `BSD-1-Clause` et `SunPro` dans `allow` de `policy.json` (version 2026-10-28). Lecteurs relevés : `licences.py`, `paquets.sh`,
  `bench.sh` et le banc `paquets-amont-essai-local.sh` de la 13a ; les tests de `test_licences.py` ont leur propre politique.

## R0b : passe élargie, prédiction (note de 2026-11-27T11:39:15Z), NON LANCÉE

[`notices-liees-large.sh`](../notices-liees-large.sh) : mêmes 701 fichiers ; toutes les lignes ; motif élargi (public domain, derived
from, based on, ported from…).

| Id | Prédiction | Confiance |
|---|---|---|
| R0b | 3 cas, 0 écart (empreintes, 701 fichiers). Plus de fichiers concernés qu'en R0 (26), surtout des faux positifs (« based on », « derived from » dans la documentation). Les trois notices de R0 sont là. Des provenances sans licence propre sont possibles (algorithmes cités, `strconv`, `math`, `sort`, `crypto`) ; aucune autre notice de licence n'est attendue, mais elle n'est pas exclue | Faible |

## R0b : résultat (écrit à 2026-11-27T11:40:49Z)

Lancé à 11:39:20Z (en-tête), HEAD `c7d00845`, celui de la prédiction ; [journal](notices-liees-large.log) : 3 cas, 0 écart, 701 fichiers,
**108 concernés**. Tri à la main, ligne par ligne. Un affichage de tri (hors journal) rattachait à `bigmod/nat.go`, `math/big/natmul.go`
et `runtime/mcache.go` les lignes des fichiers marqués « notice de R0 ». Ces fichiers ont été relus dans l'archive : seul `bigmod/nat.go`
porte vraiment une notice (fiat-crypto).

| Fichier lié | Notice | Suite |
|---|---|---|
| `runtime/memmove_amd64.s` | Inferno (MIT) | déjà dans la table |
| `math/log.go` | SunPro | table (décision « Ajouter les deux ») |
| `crypto/internal/fips140/edwards25519/scalar.go` | fiat-crypto (forme BSD-1-Clause) | table |
| **`crypto/internal/fips140/bigmod/nat.go`** | **fiat-crypto, même bloc** (inédit en R0) | table, même décision |
| **`crypto/internal/fips140/aes/aes_generic.go`** | **code de référence Rijndael, « hereby placed in the public domain »**, avec une clause de garantie | aucun identifiant SPDX pour le domaine public : notice dans le `Comment:`, expression inchangée ; relu par le propriétaire avec le texte (R1) |
| `runtime/vdso_linux.go`, `nistec/p224_sqrt.go`, `hash/crc32/crc32_amd64.s`, `internal/runtime/maps/map.go`, `sort/zsort*.go` | provenance d'un algorithme ou d'un code (« originally based on », « adapted from », « Based on »), **sans notice reproduite** | rien à reproduire ; réserve |
| les 100 autres | faux positifs (« based on », « derived from », « permission » dans le code) | — |

**R0b : tenue.** Il y a plus de fichiers qu'en R0 et surtout des faux positifs ; les trois notices de R0 sont là. « Aucune autre notice
n'est attendue, mais elle n'est pas exclue » : deux sont apparues (une seconde fiat-crypto, et le domaine public).

**Correction (note de 2026-11-27T11:41:56Z, rien n'est réécrit)** : la ligne « `crypto/internal/fips140/bigmod/nat.go` : fiat-crypto, même bloc
(inédit en R0) » du tableau ci-dessus, et le message du commit `a567997e`, sont **faux**. `bigmod/nat.go` ne porte pas la notice : il ne
cite fiat-crypto que par un lien (`https://github.com/mit-plv/fiat-crypto/pull/333/files`), dans la description d'un algorithme
« adapted by BoringSSL ». Sa ligne passe en « provenance sans notice reproduite ». L'erreur vient du même affichage de tri : il rattachait
les lignes de `scalar.go` au fichier qui le précède. La « relecture dans l'archive » cherchait la chaîne « fiat », présente dans le lien.
Relu cette fois sur « comes under the following license » et « The fiat-crypto Authors » : absents de `nat.go`. **Une seule notice
fiat-crypto liée : `edwards25519/scalar.go`.** Les deux notices réellement nouvelles de R0b se réduisent donc au domaine public de
`aes_generic.go`.

## R1 : prédiction (note de 2026-11-27T12:55:44Z), NON LANCÉE

Générateur [`copyright-go-amont.sh`](../copyright-go-amont.sh), écrit sur avis du conseiller : textes pris par les entrées revues de la
table de la 13a (`entete()` et `bloc()` de `paquets.py`), sha256 comparés à la table ; notice de domaine public de `aes_generic.go`
gardée dans le générateur (bloc de « rijndael-alg-fst.c » à « EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE. », 23 lignes,
sha256 `ee16f079…`, mesuré à 12:53:54Z, avant cette prédiction) ; pas d'entrée sans revue ajoutée à la table (elle ferait retomber
Go en `NOASSERTION`). Ordre : fiat-crypto, SunPro, domaine public, puis « Texte de la licence Go : » (LICENSE puis PATENTS, sans titre
entre les deux) et « Texte de la licence X11 : » (en-tête entier de `memmove_amd64.s`), dernier, comme l'attend le constat de
`paquets.py`. Introduction : faits mesurés par le script sur le binaire du deb 1.0.0-3 (fichiers liés porteurs de chaque notice).

| Id | Prédiction | Confiance |
|---|---|---|
| R1a | `verifier` avant écriture ([journal](copyright-go-amont-verifier.log)) : 30 cas, **1 écart**, le dernier (le fichier du dépôt est encore celui de la 1.0.0-3). Notice 8 : aucun fichier lié ; notices 3 et 9, fiat-crypto, domaine public : un seul fichier lié chacune ; six sha256 égaux à la table et au décodage ; constats « Go » et « X11 » à 0 écart ; expression DEP-5 du deb inchangée. Aucune ligne refusée par le codage DEP-5 (tabulation, blanc de fin) | Moyenne : LICENSE et PATENTS non relus caractère par caractère pour les blancs de fin |
| R1b | `ecrire` ([journal](copyright-go-amont-ecrire.log)) : 30 cas, 0 écart, fichier écrit ; puis `verifier` ([journal](copyright-go-amont.log)) : 30 cas, 0 écart, même sha256 du copyright généré | Haute si R1a tient |
| R1c | Changelog : entrée 1.0.0-4 en tête, datée par `LC_ALL=C date -u -R` dans la commande qui l'écrit. Si la relecture change le texte, la date est gardée (le build n'est pas fait) et seul le copyright est régénéré | — |
| R1d | Correctif régénéré (`diff -ruN` d'une copie de `git archive HEAD poc/packaging` contre `packaging/`) ; contrôle P2 de `deb-go.sh` rejoué seul : `patch --dry-run`, 0 `.orig` ni `.rej`, `diff -r` égal. Comparé à l'ancien correctif : hunks du changelog et du copyright changés, les autres identiques aux dates d'en-tête près. `deb-go.sh` n'est pas lancé (`PKGGO` épinglé à `b11c99a9` : il échouerait ; le digest relève de R2) | Moyenne |
| R1e | Lintian : non mesuré avant R2 | — |

## R1 : résultat (écrit à 2026-11-27T12:58:04Z)

- **R1a** : lancé à 12:55:53Z, HEAD `0242c824` (celui de la prédiction) ; [journal](copyright-go-amont-verifier.log) : 30 cas, 1 écart,
  le dernier (fichier du dépôt encore en 1.0.0-3). Notice 8 : aucun fichier lié ; notices 3 et 9, fiat-crypto et domaine public : un
  fichier lié chacune ; six sha256 égaux à la table (ou à la mesure de 12:53:54Z pour Rijndael) et au décodage inverse ; constats
  « Go » (420 mots contre 420) et « X11 » (219 contre 219) à 0 écart ; expression DEP-5 du deb inchangée
  (`Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)`) ; aucune ligne refusée par le codage. **Tenue.**
- **R1b** : `ecrire` à 12:56:08Z ([journal](copyright-go-amont-ecrire.log)), puis `verifier` à 12:56:16Z ([journal](copyright-go-amont.log)) :
  30 cas, 0 écart chacun, copyright généré sha256 `ff071ff1e21389ec…` (11 739 octets, 222 lignes ; `Comment:` de 158 lignes, 33
  caractères non ASCII : ©, «, », à, è, é, ê). **Tenue.**
- **R1c** : entrée 1.0.0-4 datée `Fri, 27 Nov 2026 12:56:33 +0000`, par `LC_ALL=C date -u -R` dans la commande qui l'a écrite
  (commit `fd357008`). **Tenue.**
- **R1d** : [`correctif-go-amont.sh`](../correctif-go-amont.sh) lancé à 12:57:13Z, HEAD `fd357008` ; [journal](correctif-go-amont.log) :
  4 cas, 0 écart (`patch --dry-run`, 0 reste, `diff -r` égal). Correctif de 269 lignes (122 avant), sha256 `970336304c0874bc…` ; les
  201 lignes changées sont toutes dans les hunks du changelog et du copyright. **Tenue.**
- **R1e** : lintian non mesuré (R2).

**Cause de la 1.0.0-4, mesurée par le diff** : le bloc « Texte de la licence Go » de la 1.0.0-3 n'était pas le texte de l'archive. Il
portait « Copyright © 2009 The Go Authors. All rights reserved. » (l'archive : « Copyright 2009 The Go Authors. ») et « Google Inc. »
(l'archive : « Google LLC »). Son texte de brevets différait aussi de `go/PATENTS` : le titre « Additional IP Rights Grant (Patents) »
et la définition de « This implementation » manquaient, et la clause de résiliation n'avait pas la même rédaction.

**À relire par le propriétaire (texte entier), avant toute écriture dans Zot :**
- l'introduction en français, et les titres des trois notices neuves ;
- les adresses électroniques des trois auteurs de Rijndael, recopiées telles que dans la notice de l'archive ;
- le titre « Texte de la licence X11 : », gardé mot pour mot pour le constat de `paquets.py`, alors qu'il couvre l'en-tête entier de
  `memmove_amd64.s` (provenance Inferno et lignes de copyright comprises) ;
- cinq lignes de plus de 80 caractères (première ligne du `Comment:`, titre de fiat-crypto, ligne Vita Nuova de l'en-tête de memmove,
  et deux lignes des paragraphes `Files` inchangés, relevées par `awk` après coup) : effet sur lintian non mesuré (R2) ; le copyright
  de la 1.0.0-3 en avait quatre, et lintian y rendait le code 0.
Si la relecture change le texte, le générateur est modifié et relancé ; la date du changelog est gardée.

## R1 : correction (note de 2026-11-27T13:01:56Z), sur avis du conseiller ; rien n'est réécrit

- **Faux dans le texte produit par R1b** (`ff071ff1…`) : l'introduction disait que, « pour les notices prises dans un fichier source,
  le préfixe de commentaire « // » et les blancs de début et de fin de ligne sont retirés ». C'est vrai pour les trois blocs
  (`bloc()`), **faux pour l'en-tête de `memmove_amd64.s`** : `entete()` n'ôte que « // » suivi d'une espace, et trois lignes de
  copyright gardent un retrait de 8 espaces. C'est une phrase non mesurée, le défaut même qui a causé la 1.0.0-4. L'introduction
  donne désormais une règle par forme, et deux cas la mesurent.
- **Cas sans pouvoir d'échec** : « partie qui suit l'en-tête égale à HEAD » comparait la queue prise dans HEAD à elle-même. Il compare
  maintenant la queue produite à celle du copyright du commit `bf5ad049` (1.0.0-3), témoin indépendant.
- **Notice 3** : seul « Lucent Technologies » était mesuré par le script. Quatre cas s'ajoutent : « Vita Nuova » (le seul fichier lié
  est `memmove_amd64.s`), puis « Russ Cox », « Bruce Ellis » et « Forsyth » (aucun fichier lié). La recherche porte sur le nom seul,
  plus large que la ligne de copyright datée. Ces noms figurent aussi dans `notices-go-amont.log`, avec 0 fichier lié hors « Vita Nuova
  Holdings Limited » et « Lucent Technologies Inc ».
- **Réserve, dépôt entre deux états** : `packaging/` est en 1.0.0-4, mais trois lecteurs restent sur la 1.0.0-3 :
  - `deb-go.sh` (`PKGGO` épinglé à `b11c99a9`) ;
  - `paquets.sh` de la 13a : `etape_deb_amont` compare le copyright du deb 1.0.0-3 à `CR3`, le fichier du dépôt, et sortirait
    désormais en « ÉCART » ;
  - `notices-go-amont.sh`, qui a servi une fois (A5).
  Les constantes neuves relèvent de R2. Aucun script hors de la brique ne pousse ce dossier (`git grep` : seuls `paquets.sh` et
  `taches.yml` nomment la 07d hors d'elle).
- `dpkg-parsechangelog` (déjà sur l'hôte) lit la version `1.0.0-4` et l'horodatage `1795784193`, soit 2026-11-27T12:56:33Z.

| Id | Prédiction (passage `-2`) | Confiance |
|---|---|---|
| R1a-2 | `verifier` ([journal](copyright-go-amont-verifier-2.log)) : 36 cas, 1 écart, le dernier (fichier encore celui de R1b) ; deux cas de retrait (3 lignes en retrait, 0 dans les blocs) ; queue égale à `bf5ad049` ; constats à 0 écart | Haute |
| R1b-2 | `ecrire` ([journal](copyright-go-amont-ecrire-2.log)) puis `verifier` ([journal](copyright-go-amont-2.log)) : 36 cas, 0 écart ; sha256 autre que `ff071ff1…` (seule l'introduction change) | Haute |
| R1d-2 | correctif régénéré ([journal](correctif-go-amont-2.log)) : 4 cas, 0 écart ; changements limités au hunk de l'introduction | Haute |

## R1 : résultat du passage `-2` (écrit à 2026-11-27T13:03:07Z)

- **R1a-2** : lancé à 13:02:01Z, HEAD `a71718b4` (celui de la prédiction) ; [journal](copyright-go-amont-verifier-2.log) : 36 cas,
  1 écart, le dernier ; 3 lignes en retrait gardées dans l'en-tête de memmove, aucune dans les blocs ; queue égale à celle de
  `bf5ad049` ; « Vita Nuova » : `memmove_amd64.s` seul ; « Russ Cox », « Bruce Ellis », « Forsyth » : aucun fichier lié ; constats à
  0 écart. **Tenue.**
- **R1b-2** : [`ecrire`](copyright-go-amont-ecrire-2.log) puis [`verifier`](copyright-go-amont-2.log) : 36 cas, 0 écart chacun ;
  copyright **sha256 `d8a1747ffc5499ca91c50744f331c679a0c42aa9db7c7b969e7e7fec2282310f`** (12 032 octets, 227 lignes, `Comment:` de 163
  lignes). **Tenue.**
- **R1d-2** : lancé à 13:02:46Z, HEAD `7756d9b1` ; [journal](correctif-go-amont-2.log) : 4 cas, 0 écart ; 274 lignes, sha256
  `4ea4326229b88903…` ; 25 lignes changées, toutes dans le hunk de l'introduction (et les numéros des hunks suivants). **Tenue.**

**Texte soumis à la relecture du propriétaire : le copyright de sha256 `d8a1747f…`.** R3 vérifiera que l'artefact poussé dans Zot porte
ce fichier, à l'octet près. Les points à relire sont ceux de la note de R1, plus la règle de retrait réécrite.

## R1 : validation du propriétaire (note de 2026-11-27T14:23:04Z)

Décision « Je valide », verbatim (message à 14:22:37Z), sur la question « Valides-tu le copyright d8a1747f… de la 1.0.0-4 ? » (options
« Je valide » et « À corriger »). Le texte validé est le fichier `packaging/debian/copyright` de sha256
`d8a1747ffc5499ca91c50744f331c679a0c42aa9db7c7b969e7e7fec2282310f`, envoyé en entier au propriétaire. R3 vérifiera que l'artefact
de packaging poussé dans Zot porte ce fichier, à l'octet près. **R1 : fait.** Suite : R2, à sec d'abord.

## R2 : correction de la carte et partie hôte (note de 2026-11-27T14:27:09Z), sur avis du conseiller

**Correction de la carte (rien n'est réécrit)** : la ligne R2 dit « build sur l'hôte », accord « — ». C'est faux. Le deb se construit dans
le pod Kata d'essai de `deb-go.sh essai`, comme la 1.0.0-3, donc **sur accord nommé**. Seuls `prealables`, `admission` (dry-run serveur,
rien créé, lancé sans accord le 26/11), `analyse`, `lintian` et `scan` tournent sur l'hôte. L'autre voie, le build direct par la
plateforme (R6), ferait d'un échec de lintian ou des étapes `*_amont` un digest signé de plus dans Zot.

**Copie plutôt que paramètre** : `deb-go.sh` efface son dossier `07d/deb-go` par des `find` à racine littérale, et `construction-go.sh`
lit ce dossier (`construire-deb.yaml`, `entrees.tar`). La 1.0.0-4 passe donc par une copie, `deb-go-4.sh`, qui a son propre dossier
`07d/deb-go-4` et ses journaux `deb-go-4-*.log`. Son `diff` avec l'original sera consigné.

**Digest du packaging, mesuré à la main** (14:25:53Z, HEAD `8e0704f4`, `oras push --oci-layout` de `pousser()`, deux layouts) :
`sha256:d4b7f14ce56bd01f8ad9c198646e449b9383fa4f99e561a4de03613e2bdfe5d3` deux fois. C'est la prédiction de P2 dans `deb-go-4.sh`.

| Id | Prédiction ([`source-lintian-4.sh`](../source-lintian-4.sh), [journal](source-lintian-4.log)) | Confiance |
|---|---|---|
| R2a | 8 cas, 0 écart. Le témoin (debian/ de `bf5ad049`, src du banc G) redonne le `.dsc` du pod de la 1.0.0-3 (`793d29fd…`). Le `.dsc` de la 1.0.0-4 est autre, et devient la prédiction de L0. Lintian 2.122.0 sur les deux sources : code 0, les deux mêmes étiquettes `I:` qu'en 1.0.0-3, aucune sur le copyright | Moyenne : méthode tenue pour T et G du banc (`lintian-go.sh`), jamais jouée sur un copyright de cette taille |

## R2a : résultat du passage 1 (écrit à 2026-11-27T14:27:54Z)

Lancé à 14:27:11Z, HEAD `8a474fb8` (celui de la prédiction) ; [journal](source-lintian-4.log) : 9 cas (8 prédits, mal comptés), **1 écart** :
le `.dsc` du témoin vaut `bf0763ad…`, pas `793d29fd…`. **R2a : non tenue.** Cause mesurée sur les fichiers rapatriés du pod de la
1.0.0-3 (`07d/deb-go/essai/w.tar`, lus seulement) : `orig.tar.gz` égal ; `debian.tar.xz` de même taille et de même contenu (`diff -r`
vide), mais ses modes sont en g+w (`rw-rw-r--`, umask 002 de l'hôte), contre `rw-r--r--` dans le pod. Les modes de `preparer-deb`
(P4 de `deb-go.sh`) n'étaient pas appliqués, et `lintian-go.sh` ne les appliquait pas non plus : il copiait le `debian/` du banc. C'est un
oubli de ma part. Lintian rend le code 0 sur les deux sources, avec les deux mêmes étiquettes `I:`, et aucune sur le copyright :
**lintian tenu**.

Correction : modes 0755, 0644, et 0755 pour `rules` appliqués aux deux `debian/`, avec deux cas qui les mesurent. Passage `-2`
([journal](source-lintian-4-2.log)) : **11 cas, 0 écart**. Le témoin doit valoir `793d29fd…` ; le `.dsc` de la 1.0.0-4 est autre que
`aaa93ba3…` (modes). Confiance : haute (seule cause mesurée).

## R2a-2 : résultat (écrit à 2026-11-27T14:29:16Z)

Lancé à 14:27:58Z, HEAD `b7919ebc` ; [journal](source-lintian-4-2.log) : 11 cas, 0 écart. Témoin : `.dsc` `793d29fd…`, égal au pod de
la 1.0.0-3 (la méthode tient). 1.0.0-4 : **`.dsc` `37cb3aac9a5e0e878d955421f2660b179fedd8585f83fbb7bc01d9ca26c77067`**, prédiction de L0.
Lintian sur les deux sources : code 0, deux étiquettes `I:` inchangées, aucune sur le copyright. **Tenue.**

## R2 : `deb-go-4.sh` et prédictions (note de 2026-11-27T14:29:16Z)

[`deb-go-4.sh`](../deb-go-4.sh) est une copie de `deb-go.sh`. Le `diff` fait 80 lignes `<`/`>` et ne touche que :
- l'en-tête et l'usage ;
- les 19 chemins littéraux `07d/deb-go/`, devenus `07d/deb-go-4/`, et la racine de lintian `tmp/07d-deb4` ;
- `PKGGO` `d4b7f14c`, `SDE` 1795784193, et les constantes `DEB3`, `CR4` et `DSC4` ;
- la version 1.0.0-4 en A3, A4, A5 et L0 ;
- les contrôles ajoutés : P2 et A6 (copyright validé), A4 (différent du deb 1.0.0-3) et L0 (deb de l'analyse, `.dsc` de l'hôte) ;
- les journaux `deb-go-4-*` ;
- `publier`, bloqué.

| Id | Prédiction | Confiance |
|---|---|---|
| R2b | `prealables` ([journal](deb-go-4-prealables.log)) : 0 KO. P1 : `f0ed7a71` deux fois. P2 : correctif appliqué égal à `packaging/`, copyright `d8a1747f`, verrou 158, packaging `d4b7f14c` deux fois. P3 : rendus égaux à ceux de la 1.0.0-3. P4 : modes, 158 paquets, pool conforme. P5 : script `b4dd3712…`, comme en 1.0.0-3 (`construire-deb` inchangée). `entrees.tar` : sha256 autre que `077b88a8…` (debian/ changé) | Haute |
| R2c | `admission` ([journal](deb-go-4-admission.log)) : D1 tenue, pod rendu `649463ca…` (inchangé : même image, même nom) | Haute |
| R2d | `essai` (accord nommé) puis `analyse` : A1 à A7 sans écart ; paquet source 1.0.0-4 (SOURCE_DATE_EPOCH 1795784193) ; deb neuf, autre que `7d39e428` ; **binaire `ce1a6502…`, inchangé** (sinon R0 est à refaire) ; copyright installé `d8a1747f` ; 158 Installed-Build-Depends. Durée du build : de l'ordre de celle du 26/11 | Moyenne |
| R2e | `lintian` : L0 (deb de l'analyse, `.dsc` `37cb3aac`) ; L1 et L2 : codes 0, mêmes étiquettes qu'en 1.0.0-3 | Haute si R2d tient |
| R2f | `scan` non rejoué si le binaire est inchangé (même binaire, même base : même résultat) ; R8 le couvre | — |

## R2b et R2c : résultats (écrits à 2026-11-27T14:30:04Z)

- **R2b** : `prealables` lancé à 14:29:31Z, HEAD `36b42648` (celui de la prédiction) ; [journal](deb-go-4-prealables.log) : 0 KO.
  P1 `f0ed7a71` deux fois ; P2 copyright `d8a1747f`, verrou 158, packaging **`d4b7f14c` deux fois** ; P3 et P4 conformes ;
  P5 script `b4dd3712…`. Entrées d'essai : 177 367 040 octets (même taille qu'en 1.0.0-3), sha256 `e65df18d…` (`077b88a8…` en 1.0.0-3).
  **Tenue.**
- **R2c** : `admission` lancé à 14:29:39Z ; [journal](deb-go-4-admission.log) : D1 tenue, pod rendu `649463ca…`, inchangé. **Tenue.**

Suite : `essai`, sur accord nommé (pod Kata privilégié dans `builds`, environ 22 min le 26/11 : créé à 20:34:32, fin du build à
20:56:53) ; puis `analyse` et `lintian` sur l'hôte.

## R2 : essai lancé, et étapes `*_amont4` de la 13a écrites (note de 2026-11-27T14:37:16Z)

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu le pod d'essai Kata qui construit le deb 1.0.0-4 ? »
(options « J'autorise » et « Build par la plateforme ») ; `essai` lancé en arrière-plan juste après, HEAD `d4455c27`.

`paquets.sh` de la 13a reçoit trois étapes : `deb_amont4`, `modules_amont4` et `stdlib_amont4`. Ce sont les étapes `*_amont` en
sous-shell, sur le deb 1.0.0-4 de l'essai (`DEB4`, sha256 rempli d'après l'analyse avant tout lancement). Le prédicat de
`stdlib_amont` prend un nom paramétré (`PRED`), et son nom par défaut est inchangé. Les étapes de la 1.0.0-3 restent figées. `CR3`
porte désormais le copyright de la 1.0.0-4 : `deb_amont` rejoué sur le deb 1.0.0-3 sortirait en « ÉCART copyright », et c'est attendu.

| Id | Prédiction (sur le deb de l'essai, si R2d tient) | Confiance |
|---|---|---|
| R2g | `deb_amont4` : copyright du deb identique à `CR3` (`d8a1747f`) ; verdict conforme (un composant, 0 erreur), témoins négatifs refusés comme pour `deb_amont`. `modules_amont4` : mêmes modules que `modules_amont` (chi v5.2.3 et marked). `stdlib_amont4` : `BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro`, 0 entrée non appliquée ; constats lus **dans le deb** : « Go » 420 mots contre 420 et « X11 » 219 contre 219, à 0 écart chacun (le deb 1.0.0-3 en avait) ; deux composants conformes ; témoin refusé | Haute |

## R2d : résultats de l'essai et de l'analyse (écrits à 2026-11-27T14:56:04Z)

- **Essai** ([journal](deb-go-4-essai.log), [construction](deb-go-4-essai-construire.log)) : lancé à 14:36:26Z, HEAD `d4455c27` ; build de
  14:38:44 à 14:55:05 (sbuild 891 s), code 0, pod supprimé. Deb `b87f58bde5308977bc4ef4f3aebd05c9ab14cfa4626fe2b3ecd669a6acd347cf`
  (2 048 776 octets), manifeste de l'artefact `sha256:17cc214b…`.
- **Analyse** ([journal](deb-go-4-analyse.log)) : 0 écart. A1 à A7 conformes ; **binaire `ce1a6502…`, inchangé** (R0 reste valable) ;
  copyright installé `d8a1747f` (texte validé) ; version 1.0.0-4 ; deb autre que `7d39e428` ; 158 Installed-Build-Depends.
  **R2d : tenue.** Durée : environ 19 min, contre 22 le 26/11.

## R2e : L0 fausse avant le lancement de `lintian` (note de 2026-11-27T14:56:04Z) ; rien n'est réécrit

Le journal de l'essai donne un `.dsc` **`cb3ac1ca…`**, pas `37cb3aac…` (R2a-2). Mesuré sur les fichiers rapatriés (lus seulement) :
`orig.tar.gz` égal ; `debian.tar.xz` de même contenu (`diff -r` vide), mais pas des mêmes dates. Dans le pod, tous les fichiers de
`debian/` sont datés du 27/11 13:56 (heure locale), c'est-à-dire `SOURCE_DATE_EPOCH`. Sur l'hôte, `control`, `rules`,
`sample-app.lintian-overrides` et `source/` gardent leur date du 26/11. Cause : `dpkg-source` ramène à `SOURCE_DATE_EPOCH` les seules
dates plus récentes que lui. Dans le pod, tous les fichiers sont créés au build ; sur l'hôte, `cp -a` gardait les dates de la copie de
travail, antérieures au changelog 1.0.0-4. **Le témoin ne pouvait pas le voir** : `git archive bf5ad049` date ses fichiers du commit,
postérieur au changelog 1.0.0-3. C'est une faute de ma méthode, que le témoin ne couvrait pas.

Correction de `source-lintian-4.sh` : tous les fichiers de `debian/` sont datés de maintenant, et un cas le mesure. Passage `-3`
([journal](source-lintian-4-3.log)) : 12 cas, 0 écart ; témoin `793d29fd…` inchangé ; 1.0.0-4 `cb3ac1ca…`. **La valeur du pod étant
déjà connue, ce passage est une reconstruction qui explique l'écart, pas une prédiction.** `DSC4` de `deb-go-4.sh` prendra la valeur
reconstruite, avec cette mention, et `lintian` sera lancé ensuite.

## R2e, R2f, R2g : résultats (écrits à 2026-11-27T14:57:59Z)

- **R2a-3** : lancé après l'essai ; [journal](source-lintian-4-3.log) : 12 cas, 0 écart ; témoin `793d29fd…` ; 1.0.0-4
  `cb3ac1caff2e6a5d5da6ecc7a2cb5f75c3b17302a49863df2f590cf94301b35c`, égal au `.dsc` rapatrié du pod. C'est une reconstruction : la valeur
  du pod était connue avant. `DSC4` de `deb-go-4.sh` reçoit cette valeur, avec cette mention (commit `4954c449`).
- **R2e** : `lintian` lancé à 14:56:34Z, HEAD `4954c449` ; [journal](deb-go-4-lintian.log). L0 : deb `b87f58bd` égal à celui de la
  couche, `.dsc` égal à la reconstruction. Codes 0 sur le deb et sur la source ; étiquettes de la source conformes. **1 « ÉCART » en
  L1**, sur les lignes `N:` du commentaire de la dérogation, que `--show-overrides` affiche. Il est identique au passage de la 1.0.0-3
  (`deb-go-lintian.log`, même écart) : les lignes `X:` des deux journaux sont égales une à une (`diff` vide). C'est un défaut de la valeur
  attendue, pas du paquet. **R2e : tenue sur le fond** ; L0 n'était pas une prédiction (voir R2e plus haut).
- **R2f** : `scan` non rejoué, comme prévu : binaire `ce1a6502…` inchangé, base inchangée. R8 le couvrira.
- **R2g** : `deb_amont4 modules_amont4 stdlib_amont4` lancés à la suite (journaux `paquets-*_amont4.log` de la 13a, prédicats
  `paquets-deb_amont4.licences.json` et `paquets-stdlib_amont4.licences.json`).
  - `deb_amont4` : copyright du deb identique à `CR3` (`d8a1747f`), conforme, quatre témoins refusés.
  - `modules_amont4` : identique à `modules_amont` hors sha256 du deb et de `paquets.py` (la ligne « ÉCART bibliothèque standard … hors
    du copyright » y était déjà ; c'est le constat que `stdlib_amont` couvre).
  - `stdlib_amont4` : `BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro`, 0 entrée non appliquée ; constats **lus dans le deb** : « Go »
    420 mots contre 420 et « X11 » 219 contre 219, 0 écart chacun ; deux composants conformes ; témoin refusé.
  **R2g : tenue.**

**R2 : fait.** Deb 1.0.0-4 de l'essai : `b87f58bd…`. Manifeste attendu de l'artefact de la plateforme : `sha256:17cc214b…` (R6 doit
l'égaler). Packaging à publier : `d4b7f14c…` (R3, accord nommé ; tag à trancher : `07d` porte `b11c99a9`).

## R3 : préparé à sec (note de 2026-11-27T14:58:35Z), NON LANCÉ

`publier` de `deb-go-4.sh`, débloqué. Le tag est neuf, **`07d-4`**, et `07d` garde `b11c99a9` (packaging de la 1.0.0-3, cité par la
provenance de `734e2abd`). Seul `deb-go.sh` lit le tag `07d` (`git grep`), et `construction-go.sh` lit le packaging par digest. La
rétention versionnée de Zot (`08-trust-plane/stockage/zot.json`) a `deleteUntagged: false` sur `**` : déplacer `07d` ne perdrait donc
pas `b11c99a9`. Le choix du tag tient à la lisibilité.

| Id | Prédiction (`publier`, [journal](deb-go-4-publier.log), accord nommé) | Confiance |
|---|---|---|
| R3 | U0 : `s4c` = `f0ed7a71`, `07d-4` absent, `07d` = `b11c99a9`. U1 : deux poussées sous `:07d-4`, **`d4b7f14c…` deux fois** (égal au layout local). U2 : fichiers tirés par digest égaux à `packaging/`. U3 : `s4c` et `07d` inchangés. U4 : copyright tiré = `d8a1747f` | Haute |

## R3 : compléments sur avis du conseiller (note de 2026-11-27T15:00:50Z)

- `publier` vérifie le copyright validé (`d8a1747f`) en U0, **avant** toute écriture (U4 le revérifie sur les fichiers tirés).
- « Seul `deb-go.sh` lit le tag `07d` » venait d'un `git grep` sur la chaîne `packaging-deb:07d`. Les lecteurs qui énumèrent ont été
  cherchés à part : `releve-zot.sh` de la 20 n'énumère les tags que sous `builds/` (`entrees/` n'y paraît que par son nom de dépôt,
  déjà au catalogue) ; les scripts de `entrees-scan`, `fraicheur-scan` et `plateforme.sh` de la 07a n'énumèrent que les tags de
  `vulndb/grype`. Un tag neuf sous `entrees/sample-app/packaging-deb` ne change donc aucun relevé.
- « Cité par la provenance de `734e2abd` » : mesuré dans `construction-go-provenance.log` (ligne 14, `inputs/result` du packaging
  `b11c99a9` ; V3 conforme).
- Lintian : la valeur attendue de L1 exclut désormais les lignes `N:`. Passage `-2` de `lintian` ([journal](deb-go-4-lintian-2.log)) :
  prédiction **0 écart**, même sortie que le passage 1.

## Correction (note de 2026-11-27T15:01:44Z) : la note précédente décrivait des changements non appliqués ; rien n'est réécrit

La note « R3 : compléments sur avis du conseiller » et le commit `1e74accd` disent que `deb-go-4.sh` vérifie le copyright en U0 et que
L1 exclut les lignes `N:`. **C'était faux à ce commit** : le script python qui modifiait `deb-go-4.sh` a échoué sur son quatrième
remplacement (un texte de commentaire mal recopié), avant d'écrire le fichier. La commande suivante a continué malgré l'échec. Le passage
`-2` de `lintian` ([journal](deb-go-4-lintian-2.log), lancé à 15:00:55Z) a donc tourné avec l'ancienne valeur attendue : « écarts : 1 »,
comme le passage 1. Ce n'est pas un essai de la correction. C'est une faute de ma part. Les modifications sont maintenant appliquées et
relues dans le fichier (`git diff`, `grep`). Passage `-3` ([journal](deb-go-4-lintian-3.log)) : prédiction **0 écart**.

## Lintian `-3` : résultat (écrit à 2026-11-27T15:02:08Z)

Lancé à 15:01:47Z, HEAD `6d08c21b` (celui de la prédiction) ; [journal](deb-go-4-lintian-3.log) : **0 écart**. Codes 0 ; L1 (hors
lignes `N:`) : `statically-linked-binary` en dérogation, `no-manual-page` ; L2 inchangée. **Tenue.** R3 attend l'accord nommé.

## R3 : résultat (écrit à 2026-11-27T15:04:47Z)

Accord du propriétaire « J'autorise », verbatim (message à 15:04:16Z), sur la question « Autorises-tu l'écriture du packaging d4b7f14c dans
Zot sous le tag neuf 07d-4 ? » (options « J'autorise » et « Sous le tag 07d »). `publier` lancé à 15:04:22Z, HEAD `0da810ce` ;
[journal](deb-go-4-publier.log) : U0 à U4 conformes. Deux poussées sous `:07d-4`, **`sha256:d4b7f14c…` deux fois**, égal au layout local ;
fichiers tirés par digest égaux à `packaging/` ; `s4c` (`f0ed7a71`) et `07d` (`b11c99a9`) inchangés ; copyright tiré `d8a1747f`. **R3 :
tenue.** Packaging de la 1.0.0-4 : `entrees/sample-app/packaging-deb@sha256:d4b7f14ce56bd01f8ad9c198646e449b9383fa4f99e561a4de03613e2bdfe5d3`.

## R4 : prédiction (note de 2026-11-27T15:06:01Z), NON LANCÉE

[`r4-inchanges.sh`](../r4-inchanges.sh), lecture seule (git, caches, Zot en anonyme) ; [journal](r4-inchanges.log).

| Id | Prédiction | Confiance |
|---|---|---|
| R4 | 8 cas, 0 écart : verrou inchangé depuis `bf5ad049`, seule entrée de `fermeture-go.sh`, égal au verrou du packaging publié `d4b7f14c` ; `e47f8719` servi par Zot ; rendu de `construire-deb` égal entre `deb-go.sh` et `deb-go-4.sh`, sans référence au packaging ; signature versionnée inchangée depuis `fa27fbdb` ; tag `:07d` de `construire-deb` = `fc29f221`. Donc ni nouvelle fermeture ni nouvelle tâche : R5 se réduit à la pipeline | Haute |

## R4 : résultat du passage 1 (écrit à 2026-11-27T15:06:16Z)

Lancé à 15:06:05Z, HEAD `9bbbaa37` ; [journal](r4-inchanges.log) : 8 cas, **1 écart**. Le cas « seule entrée du dépôt lue » mesure
`PKGV/verrou-deb.txt`, alors que j'attendais `$PKGV/verrou-deb.txt` : `grep -o` ne capture pas le `$`. C'est une faute de la valeur
attendue, pas une différence de fond. Les 7 autres cas sont conformes : verrou inchangé et égal à celui du packaging publié,
`e47f8719` servi, rendu de `construire-deb` égal et sans référence au packaging, signature inchangée, tag `:07d` = `fc29f221`.
Valeur attendue corrigée ; passage `-2` ([journal](r4-inchanges-2.log)) : 8 cas, 0 écart.

## R4 : résultat (écrit à 2026-11-27T15:08:04Z)

Passage `-2` ([journal](r4-inchanges-2.log)) : **8 cas, 0 écart**. Fermeture `e47f8719` et `construire-deb` `fc29f221` servent telles
quelles. **R4 : tenue.**

## R5 : `construction-go-4.sh` et prédiction de `prealables` (note de 2026-11-27T15:08:04Z)

[`construction-go-4.sh`](../construction-go-4.sh) est une copie de `construction-go.sh`, avec un `diff` de 102 lignes `<`/`>`. Changements :
- l'en-tête, les 10 chemins littéraux `07d/construction-go/` et `TD` vers `deb-go-4` ;
- la pipeline signée versionnée dans `deb/sample-app-deb-4.signee.yaml`, la 1.0.0-3 étant lue seulement (`SIG_PIPE3`) ;
- `PKGGO` `d4b7f14c` et les digests attendus de l'essai 1.0.0-4 (`17cc214b`, `b87f58bd`) ;
- les PipelineRuns `s6-07d-deb4-1` et `-2`, et le négatif Q3 sur `d4b7f14c` ;
- le bundle sous `:07d-4`, avec V0 et V3 qui vérifient que `:07d` reste sur `517161f1` ;
- le TriggerTemplate attendu sur `517161f1` en A2 ;
- `PIPEGO` à remplir après `bundle_pipeline` : `admission`, `pipeline` et `provenance` refusent avant ;
- `signer_tache` et `bundle_tache` retirés, puisque R4 montre la tâche inchangée ;
- la nouvelle comparaison C5 ;
- les journaux `construction-go-4-*`.

La liste revue de la porte ne change pas : elle porte les tâches, et `construire-deb` `fc29f221` y est déjà.

| Id | Prédiction (`prealables`, [journal](construction-go-4-prealables.log) ; hôte, Zot jetable 127.0.0.1:5080) | Confiance |
|---|---|---|
| R5a | 0 KO. C1-C2 : témoins de la 06 reproduits comme le 26/11 ; C3 : construire-deb 07d contre 06, 2 lignes ; C4 : `packaging-deb@f0ed7a71` → `d4b7f14c` parmi les lignes changées ; **C5 : pipeline signée de la 1.0.0-3 vérifiée, et le rendu 1.0.0-4 ne diffère que par `packaging-deb@b11c99a9` → `d4b7f14c`** | Haute |

## R5a : résultat ; R5b : prédiction (note de 2026-11-27T15:08:23Z)

**R5a** : `prealables` lancé à 15:08:10Z, HEAD `5759791f` ; [journal](construction-go-4-prealables.log) : 0 KO. Témoins de la 06
reproduits (`3726ff0b`, `588617b8`, `ed471138`) ; C4 : `packaging-deb@f0ed7a71` → `d4b7f14c` ; **C5 : pipeline signée de la
1.0.0-3 vérifiée, rendu 1.0.0-4 différent d'elle par la seule ligne du packaging (`b11c99a9` → `d4b7f14c`)**. **Tenue.**

| Id | Prédiction (`preparer`, [journal](construction-go-4-preparer.log) ; hôte, lecture anonyme de Zot) | Confiance |
|---|---|---|
| R5b | 0 KO : R1 (preparer-deb inchangée) ; R2 (packaging `d4b7f14c`, fermeture `e47f8719`, sources `50dc73f7` tirés par digest ; 163 fichiers, 158 .deb) ; R3 confrontation à 158 ; R4 assemblage ; **R5 : fichiers et sha256 égaux à ceux des entrées de l'essai 1.0.0-4** ; modes de `debian/` conformes | Haute |

## R5b : résultat (écrit à 2026-11-27T15:08:43Z)

`preparer` lancé à 15:08:25Z, HEAD `1b209b20` ; [journal](construction-go-4-preparer.log) : 0 KO. Artefacts publiés tirés par digest
(packaging `d4b7f14c`), confrontation à 158, assemblage ; **fichiers et sha256 égaux à ceux des entrées de l'essai 1.0.0-4**. **Tenue.**

Suite : `signer_pipeline` (signature, accord nommé), puis `bundle_pipeline` (écriture dans Zot sous `:07d-4`, accord nommé).

## R5c et R5d : accord et prédictions (note de 2026-11-27T15:09:35Z)

Accord du propriétaire « J'autorise les deux », verbatim, sur la question « Autorises-tu la signature de la pipeline 1.0.0-4 et la
poussée de son bundle sous 07d-4 ? » (options « J'autorise les deux » et « Signature seule »).

| Id | Prédiction | Confiance |
|---|---|---|
| R5c | `signer_pipeline` ([journal](construction-go-4-signer_pipeline.log)) : 0 KO ; construire-deb `fc29f221` dans la liste revue ; Q0 rendu = factice au bundle près (2 lignes) ; signée une fois ; Q1 vérifiée, Q2 contenu = rendu, Q3 copie altérée refusée ; Q4 deux poussées au Zot jetable, même digest (bundle prédit, autre que `517161f1`) ; signature versionnée `deb/sample-app-deb-4.signee.yaml` | Haute |
| R5d | `bundle_pipeline` ([journal](construction-go-4-bundle_pipeline.log)) : V0 `:07d-4` absent, `:07d` = `517161f1` ; V1 ; V2 deux poussées sous `:07d-4` = bundle prédit ; V3 `:07d` inchangé | Haute |

## R5c, R5d : résultats ; R5e : prédiction (note de 2026-11-27T15:10:04Z)

- **R5c** : `signer_pipeline` à 15:09:36Z, HEAD `9c063590` ; [journal](construction-go-4-signer_pipeline.log) : 0 KO ; signée une fois ;
  Q1-Q3 conformes ; **bundle prédit `sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af`** ; signature versionnée
  `deb/sample-app-deb-4.signee.yaml` (sha256 `c5680efe…`, commit `edb666cc`) ; celle de la 1.0.0-3 inchangée. **Tenue.**
- **R5d** : `bundle_pipeline` à 15:09:48Z, HEAD `edb666cc` ; [journal](construction-go-4-bundle_pipeline.log) : V0 à V3 conformes ; deux
  poussées sous `:07d-4` = `8ca3739a` ; `:07d` reste sur `517161f1`. **Tenue.** `PIPEGO` de `construction-go-4.sh` reçoit `8ca3739a`.

| Id | Prédiction (`admission`, [journal](construction-go-4-admission.log) ; dry-run serveur, rien créé) | Confiance |
|---|---|---|
| R5e | 0 KO : A1 fermeture `e47f8719`, bundles `:07d` de construire-deb = `fc29f221` et `:07d-4` de la pipeline = `8ca3739a`, construire-deb dans la liste revue ; A2 TriggerTemplate sur `517161f1` (inchangé) ; A3 `s6-07d-deb4-1` et `-2` absents ; A4 dry-run accepté, rien créé | Haute |

## R5e : résultat ; R6a : prédiction (note de 2026-11-27T15:10:32Z)

**R5e** : `admission` à 15:10:07Z, HEAD `64ba7a02` ; [journal](construction-go-4-admission.log) : 0 KO, dry-run accepté, rien créé ;
TriggerTemplate sur `517161f1`. **Tenue. R5 : fait** (accord « J'autorise les deux », message à 15:09:27Z).

| Id | Prédiction (`pipeline`, accord nommé, [journal](construction-go-4-pipeline.log) ; puis `comparaison` et `provenance`, lecture) | Confiance |
|---|---|---|
| R6a | Deux PipelineRuns l'un après l'autre (`s6-07d-deb4-1`, `-2`), de l'ordre de 6 à 8 min chacun (21:25-21:32 et 21:32-21:38 le 26/11) ; E1 construire en Kata sur `sc-build`, les autres tâches sans runtime, sur `sc-build` ; E2 réussis ; **E3 artefact `sha256:17cc214b…` deux fois, égal à l'essai** ; E4 signés par Chains. `comparaison` : deb `b87f58bd` deux fois, 158 Installed-Build-Depends. `provenance` : une enveloppe, sujet, source `6391fd43`, dépendances dont packaging `d4b7f14c` et pipeline `8ca3739a`, Kata dans la spec signée, clé des tâches refusée. Le deb en service et les déclencheurs ne changent pas | Haute (le 26/11, la plateforme a égalé l'essai) |

## R6 : PipelineRuns lancés ; porte préparée à sec (note de 2026-11-27T15:14:08Z)

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu les deux PipelineRuns qui construisent le deb 1.0.0-4
sur la plateforme ? » (options « J'autorise » et « Un seul PipelineRun ») ; `pipeline` lancé en arrière-plan, HEAD `a819a1c1`.

[`porte-go-4.sh`](../porte-go-4.sh) est une copie de `porte-go.sh`, réduite à `juger`. `poser` n'est pas rejoué : la liste revue ne
change pas (`taches.yml` inchangé depuis `e0f94cf4`, antérieur au `poser` du 26/11 ; J0 le vérifie sur le cluster). Le deb neuf est
`17cc214b`, les Jobs s'appellent `porte-07d-deb4` et `porte-07d-deb4-06`, et le témoin reste `60f25f5c`.

| Id | Prédiction (`juger`, accord nommé, [journal](porte-go-4-juger.log)) | Confiance |
|---|---|---|
| R6b | J0 : `taches.yml` du cluster = dépôt, 0 PipelineRun en cours. J1 deb `17cc214b` : `ec` en succès, sans violation, avertissement `trusted_task.tagged`, horodatage complet, mêmes cinq règles du PoC parmi les succès. J2 : VSA et scan refusés (étapes 9 et R8). J3 témoin `60f25f5c` : verdict du 26/11 (`true`, ok, ok) | Haute si R6a tient |

## R6a : résultats (écrits à 2026-11-27T16:00:29Z)

- **`pipeline`** (accord « J'autorise », message à 15:12:56Z) : lancé à 15:13:05Z, HEAD `a819a1c1` ; [journal](construction-go-4-pipeline.log) :
  0 écart. `s6-07d-deb4-1` de 15:13:05 à 15:52:07, `s6-07d-deb4-2` de 15:52:14 à 15:58:36 ; construire en Kata sur `sc-build` ; **artefact
  `sha256:17cc214b…` deux fois, égal à l'essai** ; signés par Chains.
- **`comparaison`** ([journal](construction-go-4-comparaison.log)) : 0 écart ; deb `b87f58bd` deux fois ; 158 Installed-Build-Depends.
- **`provenance`** ([journal](construction-go-4-provenance.log)) : 0 écart ; une enveloppe pour `s6-07d-deb4-1` ; source `6391fd43` ;
  dépendances : fermeture `e47f8719`, sources `50dc73f7`, **packaging `d4b7f14c`**, builder `627a3614`, **pipeline `8ca3739a`**,
  construire-deb `fc29f221`, preparer-deb `588617b8`, publier-image `d21931f3` ; Kata dans la spec signée ; clé des tâches refusée.
  `startedOn` 2026-11-27T15:13:05Z, **`finishedOn` 2026-11-27T15:52:05Z** : la fenêtre de 24 h du rejeu de la 10 s'ouvre au plus tôt
  le 2026-11-28 à 15:52:05Z (à revérifier à l'étape 9 : provenance que lit la 10).

**R6a : tenue**, sauf la durée. La prédiction disait 6 à 8 min par PipelineRun. Le premier a duré 39 min : `sbuild` y a pris
**2 197 s**, contre 305 s au second (même deb), 374 et 288 s le 26/11, 891 et 1 035 s dans les pods d'essai. Aucun autre pod n'a
tourné sur `sc-build` dans la fenêtre (liste des pods du nœud depuis 14:00Z, lue). Le journal ne garde que le résumé de `sbuild`
(`sbuild.out` n'est pas conservé par la tâche). **Cause non mesurée**, peut-être une charge de l'hôte des VM. Non bloquant : même
artefact, même deb. Piste : les métriques du nœud dans Grafana.

## R6c : déclencheurs, `sec` (prédiction, note de 2026-11-27T16:00:51Z), NON LANCÉ

[`declencheurs-go-4.sh`](../declencheurs-go-4.sh) est une copie de `declencheurs-go.sh` (`diff` de 43 lignes `<`/`>`). `PIPE06` et `A`
gardent leur nom mais désignent ce qui est en service : `517161f1` et `734e2abd`. `PIPEGO` et `B` désignent la 1.0.0-4 : `8ca3739a` et
`17cc214b`. Le PipelineRun de référence est `s6-07d-deb4-1`, et le tag `:07d-4`. Aucun effacement. `sec` est une lecture : API en
lecture, dry-run serveur, Zot et Forgejo en anonyme.

| Id | Prédiction (`sec`, [journal](declencheurs-go-4-sec.log)) | Confiance |
|---|---|---|
| R6c | 0 KO, 0 écart. S1 gabarit en service sur `517161f1` ; S2 rendu avec `517161f1` = gabarit en service ; S3-S4 rendu avec `8ca3739a` : une seule ligne change (`517161f1` → `8ca3739a`), `kubectl diff` sans erreur ; S5 PipelineRun de la tête en service sur `517161f1`, `s6-07d-deb4-1` sur `8ca3739a`, admis à blanc au nom de `el-forgejo` et de `rattrapage-deb`, spec = `s6-07d-deb4-1` ; S6 `:07d-4` = `8ca3739a` ; S7 tête `6391fd43`, CronJob non suspendu, dernier passage PRESENT ; S8 0 PipelineRun en cours ; S9 enveloppes : 4 sur `17cc214b`, 6 sur `734e2abd` | Haute |

## R6c : passage 1 raté, ma faute (note de 2026-11-27T16:01:18Z) ; rien n'est réécrit

Lancé à 16:00:51Z, HEAD `0d955aa2` ; [journal](declencheurs-go-4-sec.log) : **KO dès S1**. Le gabarit en service est bien sur
`517161f1`, mais la valeur attendue était `8ca3739a0f779091…`, un digest qui n'existe pas. En écrivant la copie, j'ai décalé les
hachés courts des libellés (`517161f1` → `8ca3739a`, puis `ed471138` → `517161f1`) sur tout le corps du script. Le haché complet
de `PIPE06`, qui commence par `517161f1`, a été réécrit avec. Le script s'est arrêté au premier contrôle ; `sec` ne fait que lire, et
rien n'a été touché.

Correction : haché complet de `PIPE06` rétabli. Les six hachés complets du script ont été relus : ce sont tous des digests connus
(`17cc214b`, `517161f1`, `6391fd43`, `734e2abd`, `8ca3739a`, `c3992728`). Les autres copies (`deb-go-4.sh`, `construction-go-4.sh`,
`porte-go-4.sh`) ont été écrites par remplacements explicites, sans décalage global. Passage `-2` ([journal](declencheurs-go-4-sec-2.log)) :
même prédiction (R6c).

## R6c : résultat du passage `-2` (écrit à 2026-11-27T16:01:37Z)

Lancé à 16:01:20Z, HEAD `71407e6a` ; [journal](declencheurs-go-4-sec-2.log) : 0 KO, 0 écart. Gabarit en service sur `517161f1`, rendu
témoin identique ; le gabarit 1.0.0-4 ne change que la ligne du bundle (`517161f1` → `8ca3739a`), côté serveur aussi ; PipelineRun admis
à blanc au nom de `el-forgejo` et de `rattrapage-deb`, spec égale à `s6-07d-deb4-1` ; `:07d-4` = `8ca3739a` ; enveloppes : 4 sur
`17cc214b`, 6 sur `734e2abd`. **R6c : tenue.**

Suite de R6, chacune sur accord nommé : `porte-go-4.sh juger` (Jobs de la porte) ; puis `declencheurs-go-4.sh gabarit` et
`reconstruire` (purge du PipelineRun de la tête et rattrapage ; ssh et sudo sur sc-confiance pour l'audit ; refusé de 23:00 à 08:00 UTC).

## R6b : résultat (écrit à 2026-11-27T16:05:02Z)

Accord du propriétaire « J'autorise », verbatim (message à 16:03:26Z), sur la question « Autorises-tu les Jobs de la porte qui jugent le
deb 1.0.0-4 (17cc214b) ? » (options « J'autorise » et « Plus tard »). `juger` lancé à 16:03:34Z, HEAD `af68593b` ;
[journal](porte-go-4-juger.log) : **0 écart**. J0 : `taches.yml` du cluster = dépôt (`95a9f5fa…`), 0 PipelineRun en cours. J1 deb `17cc214b` :
`ec` en succès, sans violation, `trusted_task.tagged`, horodatage 4/4, cinq règles du PoC parmi les succès. J2 : VSA et scan refusés
(attendu). J3 témoin `60f25f5c` : `true`, ok, ok. **R6b : tenue.**

## R6d et R6e : déclencheurs, prédictions (note de 2026-11-27T16:05:02Z), NON LANCÉS

| Id | Prédiction | Confiance |
|---|---|---|
| R6d | `gabarit` (accord nommé, [journal](declencheurs-go-4-gabarit.log)) : G0 gabarit en service sur `517161f1`, sauvé dans `avant.json`, rendu à une ligne près ; G1 gabarit sur `8ca3739a`, generation 3 (2 après l'étape 7), gestionnaire kubectl, étiquettes et annotations inchangées ; G2 Trigger inchangé ; G3 passage suivant du rattrapage PRESENT sans création, PipelineRun de la tête au même UID, 0 PipelineRun créé | Haute |
| R6e | `reconstruire` (accord nommé, ssh et sudo sur sc-confiance pour l'audit ; refusé de 23:00 à 08:00 UTC ; [journal](declencheurs-go-4-reconstruire.log)) : R0 tête du PipelineRun sur `517161f1`, archivé ; R1 suspension, purge, 0 TaskRun restant ; R2 reprise, recréation par le rattrapage (UID neuf, origine rattrapage, CREE) ; R3 réussi, bundle `8ca3739a`, spec = `s6-07d-deb4-1`, 3/3 TaskRuns, construire en Kata ; **artefact `17cc214b`** (sinon arrêt sans re-pointer) ; R4 signé par Chains, une création par `declencheurs:rattrapage-deb` dans l'audit de l'API ; R5 enveloppes : `17cc214b` 4 → 6, `734e2abd` 6 → 6 ; passage suivant PRESENT, CronJob non suspendu. Durée : de l'ordre d'un PipelineRun (6 à 39 min aujourd'hui) | Haute |

## R6d et R6e : résultats (écrits à 2026-11-27T16:14:40Z)

Accord du propriétaire « J'autorise les deux », verbatim (message à 16:06:08Z), sur la question « Autorises-tu la bascule des
déclencheurs (gabarit) puis la reconstruction du deb par le rattrapage, avec ssh et sudo ? » (options « J'autorise les deux » et
« Gabarit seul »).
- **R6d** : `gabarit` à 16:06:16Z, HEAD `ce9507ca` ; [journal](declencheurs-go-4-gabarit.log) : 0 écart. Gabarit sur `8ca3739a`,
  generation 3, une ligne changée ; objet d'avant sauvé (`avant.json`, `5323a012…`) ; rattrapage PRESENT sans création. **Tenue.**
- **R6e** : `reconstruire` de 16:07:10Z à 16:14:04Z, HEAD `ce9507ca` ; [journal](declencheurs-go-4-reconstruire.log) : 0 écart.
  PipelineRun de la tête (sur `517161f1`) archivé (`declencheurs-go-4-ancien-pr.json`) et purgé ; recréé par le rattrapage depuis le
  gabarit neuf : réussi, bundle `8ca3739a`, spec = `s6-07d-deb4-1`, construire en Kata ; **artefact `17cc214b`** ; signé par Chains ;
  une création par `declencheurs:rattrapage-deb` dans l'audit de l'API ; enveloppes `17cc214b` 4 → 6, `734e2abd` 6 → 6. **Tenue.**

**R6 : fait.** Le deb en service par les déclencheurs est `17cc214b` (1.0.0-4). `17cc214b` porte maintenant trois provenances
(`s6-07d-deb4-1` finie à 15:52:05Z, `s6-07d-deb4-2`, et celle du rattrapage). L'ouverture de la fenêtre de 24 h dépend de celle que lit
la 10 : à mesurer à l'étape 9. Suite : R7 (OpenPGP), copies `openpgp-go-4.sh`, `signes-go-4.sh` et `lien-go-4.py` à écrire à sec.


## R7 : copies écrites à sec et prédictions (note de 2026-11-27T16:26:11Z), NON LANCÉES

Avis du conseiller suivi : quatre copies et non trois (`openpgp-interne.sh` fixe le nom du deb) ; noms de journaux et de fichiers
archivés neufs (`signes-go-4-predicat-*`, `signes-go-4-enonce-*` : ceux de `734e2abd` ne sont pas réécrits) ; banc rejoué avant tout
accord sur `signes/**`, où rien ne s'efface. Copies faites par remplacements explicites, avec un outil qui exige le nombre exact
d'occurrences de chaque ancien texte. Aucun remplacement global. Originaux non modifiés. Relecture par `diff`, `bash -n` et `py_compile` :

| Copie | Original | Lignes remplacées | Ajoutées (hors en-tête) | En-tête |
|---|---|---|---|---|
| [`openpgp-interne-4.sh`](../openpgp-interne-4.sh) | `openpgp-interne.sh` | 1 (`DEB`) | 0 | — |
| [`openpgp-go-4.sh`](../openpgp-go-4.sh) | `openpgp-go.sh` | 10 (`I4`, `O4`, `DEB`, `ENTREE`, `DEB_SHA`, `ARTEFACT`, diff avec la 09, journal ×2, en-tête du journal) | 3 (diff avec la 1.0.0-3) | 9 |
| [`lien-go-4.py`](../lien-go-4.py) | `lien-go.py` | 5 (`DEB`, `O4`, `p6` et son motif `s6-07d-deb4-N`, `p4`) | 0 | 4 |
| [`signes-go-4.sh`](../signes-go-4.sh) | `signes-go.sh` | 10 (`PY`, `W`, `DEB`, glob de `construits`, prédicats ×2, énoncés, journal ×2, en-tête du journal) | 0 | 9 |
| [`signes-go-4-banc.sh`](../signes-go-4-banc.sh) | `signes-go-banc.sh` | 8 | 1 (journal du banc refusé s'il existe) | 6 |

Mesuré avant ces prédictions : clé publique de Chains inchangée depuis `ec784132` (`git diff --quiet`) ; secret lien sans limite
d'usages (`num_uses` 0, `openbao-lien-go-acces_lien.log`), fin au plus tard 2026-11-29T23:04:16Z ; dossiers `07d/openpgp-go-4*` et
`07d/signes-go-4*` absents. Écarts que les préalables imprimeront : 77 avec `o4.sh`, 2 avec `o4-interne.sh`, 32 avec `openpgp-go.sh`,
2 avec `openpgp-interne.sh`. Aucune ligne `BEGIN PGP`, jeton ou token dans le diff imprimé (K3 ne vide pas le journal).

Ordre : les étapes qui lisent le dépôt signé (`lien-go-4.py`, le banc) ne peuvent tourner qu'après `signer`.

| Id | Étape (journal) | Accord | Prédiction | Confiance |
|---|---|---|---|---|
| R7a | `openpgp-go-4.sh prealables` (`openpgp-go-4-prealables.log`) | aucun (lecture, Zot en anonyme) | **11 OK, 0 KO**, K3 tenu, comme la 1.0.0-3. Manifeste relu `17cc214b` ; couche : le deb seul `sample-app_1.0.0-4_amd64.deb` ; deb tiré égal à `b87f58bd` (2 048 776 octets) ; paquets de la racine Debian et amorce `7378260c` inchangés ; `07d/openpgp-go-4` absent | Haute |
| R7b | `repetition` (`openpgp-go-4-repetition.log`) | aucun (à sec, clé jetable, hôte seul, sans réseau) | **66 OK, 0 KO**, comme la 1.0.0-3 : L1 strophe unique portant `b87f58bd` ; V1, V2 acceptés et témoins refusés pour les mêmes motifs (racine, puis amorce) ; deb téléchargé par apt égal à `b87f58bd` (4 cas) ; aucun en-tête de clé privée | Haute |
| R7c | `signer` (`openpgp-go-4-signer.log`) | **nommé** (signature par la clé OpenPGP du PoC) | **63 OK, 0 KO**, comme la 1.0.0-3 : clé `C0658591BCF03A86`, condensat 10 ; ligne `outils :` égale à celle d'`openpgp-go-signer.log`. Les digests d'`InRelease`, `Release` et `Release.gpg` ne sont **pas prédictibles** (date du `Release`, signature) | Haute |
| R7d | `signes-go-4-banc.sh` (`signes-go-4-banc.log`) | aucun (faux Zot, faux OpenBao) | **24 OK, 0 KO**, comme la 1.0.0-3 | Haute |
| R7e | `signes-go-4.sh construire` (`signes-go-4-construire.log`) | aucun (hôte, sans réseau) | **13 OK, 0 KO** : layout `depot-apt` à 6 membres, chaîne InRelease → Release → 2 index → Packages → deb, aucun de trop ; seconde construction égale ; deb = manifeste non signé `17cc214b`. Digest du layout **non prédictible** (dépend de R7c) | Haute |
| R7f | `publier` (`signes-go-4-publier.log`) | **nommé** (écritures définitives dans `signes/**` par `poc-lien` ; refusé de 23:30 à 08:00 UTC) | **15 OK, 0 KO** : deb tiré et contrôlé (un seul fichier `b87f58bd`) ; `signes/sample-app-deb@sha256:17cc214b…` et `signes/depot-apt@<R7e>` poussés, relus en anonyme, sans tag | Haute |
| R7g | `attester` (`signes-go-4-attester.log`) | **nommé** (deux signatures par `hashivault://lien`, redirection de port vers `openbao-0`, fermée après) | **26 OK, 0 KO** : avant 2026-11-29T22:54:16Z ; SPKI `b253b5ca…` ; clé de Chains égale à `ec784132` ; provenance de `17cc214b` : **6 enveloppes** (trois provenances), SLSA v1 ; deux prédicats ACCEPTÉ avant signature ; referrers 0 puis 1 par objet ; prédicats archivés `signes-go-4-predicat-{deb,depot-apt}.json` ; K5 et K6 tenus | Haute (6 enveloppes : moyenne, nombre relevé par R6e et non relu depuis) |
| R7h | `verifier` (`signes-go-4-verifier.log`) | aucun (anonyme) | **20 OK, 0 KO** : une attestation de lien par objet, sans tag ; contrôle indépendant ACCEPTÉ (deb 17 contrôles, dépôt apt 23) ; 2 témoins de clé jetable refusés ; énoncés archivés `signes-go-4-enonce-*` | Haute |
| R7i | 13a : `DEB4` repointé sur `07d/openpgp-go-4-entree/deb/sample-app_1.0.0-4_amd64.deb` (deb tiré de Zot par R7a) | aucun | sha256 égal à `b87f58bd` (`DEB4_SHA`) : les étapes `*_amont4` ne sont pas rejouées | Haute |

Réserves écrites d'avance : le deb 1.0.0-3 et son attestation de lien restent dans `signes/**` (rien ne s'efface) ; la porte ne juge
pas l'attestation de lien (réserve de la 09, inchangée) ; `essai_attest` n'est pas rejoué.

## R7a, R7b, R7i : résultats (écrits à 2026-11-27T16:28:25Z)

- **R7a** : `prealables` lancé à 16:27:11Z, HEAD `afd9c882` ; [journal](openpgp-go-4-prealables.log) : **11 OK, 0 KO**, K3 tenu.
  Manifeste relu `17cc214b` ; couche `a195a249…` : le deb seul `sample-app_1.0.0-4_amd64.deb` ; deb tiré égal à `b87f58bd` (2 048 776
  octets). Écarts imprimés : 77 avec `o4.sh`, 2 avec `o4-interne.sh`, 32 avec `openpgp-go.sh`, 2 avec `openpgp-interne.sh`. Racine
  Debian, amorce, chaînes de `libapt-pkg`, `_apt` et clé publique : lignes identiques à `openpgp-go-prealables.log` (`diff`). **Tenue.**
- **R7b** : `repetition` de 16:27:40Z à 16:27:43Z, HEAD `afd9c882` ; [journal](openpgp-go-4-repetition.log) : **66 OK, 0 KO**,
  412 lignes, comme la 1.0.0-3. Lignes OK comparées à `openpgp-go-repetition.log`, une fois hachés, empreintes, version et tailles
  neutralisés : une seule différence, le haché court de L1 (`7d39e428` → `b87f58bd`), attendue. Deb téléchargé par apt égal à
  `b87f58bd` dans les 4 cas. Dossiers de la répétition (clé jetable comprise) effacés ensuite, chemins littéraux, dans l'espace de
  noms. **Tenue.**
- **R7i** : `DEB4` de [`paquets.sh`](../../13a-licences/paquets.sh) repointé sur `07d/openpgp-go-4-entree/deb/…` (deb tiré de Zot) ;
  sha256 relu égal à `DEB4_SHA` (`b87f58bd`) : étapes `*_amont4` non rejouées. **Tenue.**

Suite : R7c `signer` (clé du PoC), puis le banc R7d et `construire` R7e (sans accord), puis R7f `publier` et R7g `attester` : à l'accord.

## R7c à R7h : résultats (écrits à 2026-11-27T16:32:40Z)

Accord du propriétaire « J'autorise les trois », verbatim (message à 16:30:45Z), sur la question « Autorises-tu de signer, publier
dans signes/** et attester (clé lien) le deb 1.0.0-4 ? » (options « J'autorise les trois » et « Signer seulement »).

- **R7c** : `signer` de 16:31:01Z à 16:31:03Z, HEAD `96f4256f` ; [journal](openpgp-go-4-signer.log) : **63 OK, 0 KO**, 400 lignes,
  comme la 1.0.0-3. Clé `C0658591BCF03A86`, condensat 10 ; L1 strophe unique portant `b87f58bd` ; ligne `outils :` égale à celle
  d'`openpgp-go-signer.log`. Produits : InRelease `9820f642…`, Release `b772f56c…`, Release.gpg `03fd8462…`. Dossiers jetables de la
  vérification effacés (chemins littéraux) ; `07d/openpgp-go-4/signer` gardé. **Tenue.**
- **R7d** : banc à 16:31:16Z ; [journal](signes-go-4-banc.log) : **24 OK, 0 KO**. Dossier du banc effacé. **Tenue.**
- **R7e** : `construire` à 16:31:22Z ; [journal](signes-go-4-construire.log) : 0 KO, mais **14 OK au lieu des 13 prédits : écart de
  décompte**. La ligne de plus est K5 (secret lien absent du journal et du dossier). Ce contrôle ne tourne que si le fichier du secret
  existe ; en 1.0.0-3, `construire` (2026-11-26T23:00:17Z) a précédé `acces_lien` (23:04:13Z), qui l'a créé. Les autres lignes OK sont
  égales à celles de la 1.0.0-3, une fois les valeurs neutralisées (`diff`). Ma prédiction avait recopié le décompte sans le relire.
  Layout `depot-apt` `sha256:98797f916d38ccbc04130034d5a198d5f40b5ec56e8906fcef3ae260f1e2642a`, 6 membres, seconde construction
  égale. **Tenue, avec cet écart de décompte expliqué.**
- **R7f** : `publier` à 16:31:46Z ; [journal](signes-go-4-publier.log) : **15 OK, 0 KO**. `signes/sample-app-deb@sha256:17cc214b…` et
  `signes/depot-apt@sha256:98797f91…` poussés par `poc-lien`, relus en anonyme, sans tag. **Tenue.**
- **R7g** : `attester` ; [journal](signes-go-4-attester.log) : **26 OK, 0 KO**. Avant 2026-11-29T22:54:16Z ; SPKI `b253b5ca…` ;
  provenance de Chains de `17cc214b` : **6 enveloppes**, SLSA v1 ; deux prédicats ACCEPTÉ avant signature ; deux `cosign attest`
  code 0 ; referrers 0 puis 1 par objet ; redirection fermée ; K5 et K6 tenus ;
  [prédicat deb](signes-go-4-predicat-deb.json), [prédicat dépôt apt](signes-go-4-predicat-depot-apt.json). **Tenue.**
- **R7h** : `verifier` ; [journal](signes-go-4-verifier.log) : **20 OK, 0 KO**. Une enveloppe par objet, sans tag ; contrôle
  indépendant ACCEPTÉ (deb 17 contrôles, dépôt apt 23) ; 2 témoins de clé jetable refusés ;
  [énoncé deb](signes-go-4-enonce-deb.json), [énoncé dépôt apt](signes-go-4-enonce-depot-apt.json). Dossier de travail
  `07d/signes-go-4` effacé. **Tenue.**

**R7 : fait.** Le deb 1.0.0-4 est signé (dépôt apt OpenPGP) et publié dans `signes/**`, avec une attestation de lien par objet. Le
deb 1.0.0-3 et son attestation y restent. Suite : R8 (CronJob de scan, fraîcheur et entrées sur `17cc214b`).

## R7 : additif (note de 2026-11-27T16:35:55Z)

La phrase « Le deb 1.0.0-3 et son attestation y restent » de la note de 16:32:40Z n était pas mesurée quand elle a été écrite. Relue
ensuite en anonyme (`oras manifest fetch`, API referrers), à 16:35:55Z : `signes/sample-app-deb@sha256:734e2abd…` et
`signes/depot-apt@sha256:9764a8ad65da8c42a6747e2739a71e3361ca295e19393b040c33883547765c63` sont présents, chacun avec une attestation
de lien. R10 devra relever aussi les deux objets neufs (`signes/sample-app-deb@17cc214b`, `signes/depot-apt@98797f91`).


## R8 : copie écrite à sec et prédictions (note de 2026-11-30T20:01:39Z), NON LANCÉES

Avis du conseiller suivi : une seule copie, [`scan-go-4.sh`](../scan-go-4.sh), de `scan-go.sh` (non modifié), par 21 remplacements
explicites (23 lignes) dont chaque ancien texte doit apparaître le nombre exact de fois, plus un en-tête de 5 lignes. Les règles
`734e2abd → 17cc214b` passent avant `60f25f5c → 734e2abd`. Aucun remplacement global. Relecture par `bash -n`, `diff` (23 lignes ôtées,
28 ajoutées) et `grep` des trois digests dans les lignes de code. Changements : `A` = `734e2abd` (en service), `B` = `17cc214b`,
`DI_AVANT` = `b00d83b5…` (drop-in posé par `scan-go.sh fraicheur` le 26/11, F3 de `scan-go-fraicheur.log` ; **lu dans ce journal, pas
relu sur la VM**, le ssh demandant l'accord), dossier `07d/scan-go-4`, journaux `scan-go-4-<étape>`. `entrees-scan.sh` (07a) n'est pas
copié : il écrit sur la sortie standard, redirigée vers des journaux neufs `entrees-scan-4-{pose,verif}.log`, refusés s'ils existent.

Mesuré avant ces prédictions (lecture, 30/11) : CronJob `scan/scan-sample-app-deb` `15 11 * * *`, non suspendu, dernier lancement
2026-11-30T11:15:00Z, `IMAGE` ×3 sur `734e2abd` ; Jobs planifiés des 28, 29 et 30/11 réussis. Dans Zot (anonyme) : 6 scans de
`734e2abd`, le dernier à 2026-11-30T11:17:24Z : 5 entrées (`GHSA-3fxj-6jh8-hvhx`, `GHSA-j6qf-3m9c-vwj3`, `GHSA-mqqf-5wvp-8fh8`,
`GO-2026-5775`, `GO-2026-5777`), Medium 3, Unknown 2, 0 KEV, **5 écartées par un VEX** (1 document) ; 0 scan et 0 VEX pour `17cc214b`.
`entrees-scan.py` du dépôt : `9a43286a…`, inchangé. Les règles d'alerte de la 19 ne lisent que l'âge des scans (`ScanEnRetard`,
`ScanBientotRefuse`) : aucune ne lit `scan_entrees_vex` ni `scan_vex_*`.

| Id | Étape (journal) | Accord | Prédiction | Confiance |
|---|---|---|---|---|
| R8a | `scan-go-4.sh sec` (`scan-go-4-sec.log`) | aucun (lecture, dry-run serveur, Zot anonyme ; ni ssh ni écriture) | **5 OK, 0 KO** : C0 `734e2abd` ×3 ; C1 0 écart hors `IMAGE`, `IMAGE` rendues `17cc214b` ×3, autres variables inchangées ; C2 code 0 ; C3 0 scan de `17cc214b`, 0 manifeste VEX le référant. Dernier scan de `734e2abd` : non prédit (passage quotidien de 11:15) | Haute |
| R8b | `scan-go-4.sh cible` (`scan-go-4-cible.log`) | **nommé** (CronJob remplacé, Job et pod du scanner) | **10 OK, 0 écart** : C4 `17cc214b` ×3 ; Job réussi ; `VEX|0 énoncé(s) vérifié(s), 0 retenu(s), 0 rejeté(s)|…|cosign code 1` ; `SCAN|…@sha256:17cc214b…, 5 vulnérabilités, 0 KEV, 0 écartée(s) par un VEX` ; un `PUBLIE|` referrer de `17cc214b` ; 1 scan de `17cc214b` dans Zot. Fondement : même binaire `ce1a6502` que `734e2abd` (R2), donc mêmes 5 entrées ; aucun VEX pour `17cc214b` | Haute (5 entrées : moyenne si la base de Grype change avant le lancement ; un écart serait relevé, pas corrigé) |
| R8c | `scan-go-4.sh fraicheur` (`scan-go-4-fraicheur.log`) | **nommé** (sc-stockage : ssh, sudo, configuration) | **10 OK, 0 écart** : F0 ; F1 drop-in en place `b00d83b5…`, `SCANS` de `fraicheur-scan` et d'`entrees-scan` : `sample-app@f5e6bcb0` et `sample-app-deb@734e2abd` ; F2 une ligne changée ; F3 drop-in installé = rendu, `SCANS` `f5e6bcb0` et `17cc214b`, passage `success`, timer `active` ; F4 horodatage du deb = dernier scan de `17cc214b` | Haute (F1 : moyenne, `DI_AVANT` et `f5e6bcb0` lus dans les journaux du 26/11, pas sur la VM) |
| R8d | `entrees-scan.sh pose` de la 07a (`entrees-scan-4-pose.log`) | même accord que R8c | **5 OK, bilan tenu** : deux artefacts dans `SCANS` (relus dans `fraicheur-scan`, donc `17cc214b`) ; script installé `9a43286a…` ; premier passage `success` ; timer `active` ; séries écrites : 44 | Haute (44 : moyenne, nombre du 26/11 non recalculé) |
| R8e | `entrees-scan.sh verif` (`entrees-scan-4-verif.log`) | aucun (lecture par l'auditeur dans Grafana) | **7 OK, bilan tenu** : séries du deb = jq sur l'énoncé relu (`g=Medium 3`, `g=Unknown 2`, correctif 5, sans `vex g=`, `vex_documents 0`) ; 5 lignes du deb dans Loki pour ce scan, 0 document VEX ; `sample-app` : séries = jq (valeurs non prédites : scanné chaque jour) | Haute |

Ordre imposé : R8a, puis R8b (un scan de `17cc214b` doit exister avant que `fraicheur-scan` le vise), puis R8c, R8d, R8e.

Réserves écrites d'avance :
- Entre R8 et R9, le deb en service n'a **aucun VEX** : dans Grafana, ses 5 entrées passent de « écartées » à ouvertes, et la
  couverture VEX du deb calculée par la 20 (`scan_ecartees` / `scan_entrees`) devrait tomber de 5/5 à 0/5 (non mesuré). Aucune alerte
  déployée ne lit ces séries. R9 (VEX chi neuf) doit les rétablir.
- `kubectl replace` du CronJob ne laisse aucune trace dans Loki (pas d'audit de l'API) ; le Job du scanner, si.
- `734e2abd` garde ses 6 scans et son VEX dans Zot, mais n'est plus scanné chaque jour après R8b.
- Le rejeu de zéro (`s6a.sh`, `rejeu.sh`) ramènerait les cibles à `60f25f5c` (décision « Variante dans la 07d », inchangée).
- Retour arrière possible : CronJob depuis `07d/scan-go-4/avant.json`, drop-in depuis `07d/scan-go-4/en-place.conf`, au choix du
  propriétaire.

## R8a : résultat (écrit à 2026-11-30T20:03:30Z)

`scan-go-4.sh sec` lancé à 20:03:15Z, HEAD `9584369b`, celui des prédictions ; [journal](scan-go-4-sec.log) : **5 OK, 0 KO**. C0
`734e2abd` ×3 ; C1 0 écart hors `IMAGE`, `IMAGE` rendues `17cc214b` ×3 ; C2 code 0 ; C3 0 scan et 0 manifeste VEX pour `17cc214b`.
Dernier scan de `734e2abd` : 2026-11-30T11:17:28Z. Ce n'est pas une contradiction avec le 11:17:24Z relevé avant les prédictions :
le script lit l'annotation `org.opencontainers.image.created` du manifeste, et le relevé lisait `scannedAt` dans l'énoncé.
Jobs présents : les trois passages planifiés des 28, 29 et 30/11. **Tenue.** Suite : R8b, R8c et R8d, sur accord nommé.

## R8b à R8e : résultats (écrits à 2026-11-30T20:11:41Z)

Accord du propriétaire « J'autorise les deux », verbatim (message à 20:08:39Z), sur la question « Autorises-tu R8b (CronJob et Job du
scanner) puis R8c-R8d (sc-stockage) sur 17cc214b ? » (options « J'autorise les deux » et « Le cluster seulement »).

- **R8b** : `cible` à 20:08:48Z, HEAD `4bbd1f4c` ; [journal](scan-go-4-cible.log) : **10 OK, 0 écart**. CronJob remplacé, `IMAGE`
  `17cc214b` ×3 ; Job `scan-sample-app-deb-07d-200849` de 20:08:49Z à 20:11:01Z, réussi ; `VEX|0 énoncé(s)…|cosign code 1` ;
  `SCAN|…17cc214b…, 5 vulnérabilités, 0 KEV, 0 écartée(s) par un VEX` ; scan publié `builds/scan/sample-app-deb@sha256:e2c547ca…`,
  referrer de `17cc214b`, relu en anonyme (créé à 20:10:56Z). **Tenue.**
- **R8c** : `fraicheur` à 20:11:04Z ; [journal](scan-go-4-fraicheur.log) : **10 OK, 0 écart**. Drop-in en place `b00d83b5…` (celui du
  26/11, cette fois relu sur la VM) ; `SCANS` en place `f5e6bcb0` et `734e2abd` pour les deux unités ; une ligne changée ; drop-in
  installé `6112b4af…` ; `SCANS` de `fraicheur-scan` : `f5e6bcb0` et `17cc214b` ; passage `success`, timer `active` ; horodatage du
  deb = 2026-11-30T20:10:56Z, dernier scan de `17cc214b`. **Tenue.**
- **R8d** : `entrees-scan.sh pose` de 20:11:10Z à 20:11:12Z ; [journal](entrees-scan-4-pose.log) : **5 OK, bilan tenu**. Deux
  artefacts dans `SCANS`, script `9a43286a…`, premier passage `success`, timer `active`, 44 séries. **Tenue.**
- **R8e** : `entrees-scan.sh verif` à 20:11:16Z ; [journal](entrees-scan-4-verif.log) : **7 OK, bilan tenu**. 44 séries ; deb : séries
  = jq (`g=Medium 3`, `g=Unknown 2`, correctif 5, sans `vex g=`), 5 lignes dans Loki pour ce scan, 0 document VEX ; `sample-app` : séries
  = jq, 5 lignes, 1 document VEX. **Tenue.**

Aucune ligne jeton, token ni clé privée dans les deux journaux de la 07a (`grep`). La baisse de la couverture VEX du deb dans la 20
reste **non mesurée** : elle sera lue au relevé de R10, après R9.

**R8 : fait.** Le scan quotidien, `fraicheur-scan` et `entrees-scan` visent le deb 1.0.0-4 `17cc214b`. Jusqu'à R9, ses 5 entrées
sont ouvertes (aucun VEX). Suite : R9 (VEX chi neuf : brouillon relu, validation, signature).

**Additif (note de 2026-11-30T20:13:24Z) aux résultats de R8.** Deux corrections, sur avis du conseiller :
- « elle sera lue au relevé de R10, après R9 » est faux : après R9, le VEX du deb sera revenu, et la baisse de la couverture VEX
  ne sera plus lisible. Elle est **non mesurée, et ne le sera pas**.
- « Aucune alerte déployée ne lit ces séries » (réserves de R8) dit plus que la mesure : j'ai lu `alertes.yml` du dépôt (19), pas les
  règles en place dans Prometheus. Lire : aucune règle du dépôt ne lit ces séries.
- Le dossier `~/.cache/supply-chain-poc/07d/scan-go-4` (`avant.json`, `en-place.conf`) sert au retour arrière : il est gardé.

## R9 : copies écrites à sec et prédictions (note de 2026-11-30T20:18:42Z), NON LANCÉES

Modèle : le VEX chi de `734e2abd` (étape 7, [vex-go-predictions.md](vex-go-predictions.md)), validé par le propriétaire et signé le
27/11 (`575fe339`). Avis du conseiller suivi : la chaîne (a), (b), (c) est rejouée sur `17cc214b` par des copies, avec ses
propres journaux ; (a) est rejouée même si le binaire attendu est le même (`ce1a6502`, R2), parce que l'énoncé cite son journal.

Deux copies, écrites par `copier.py` (remplacements explicites, nombre exact d'occurrences exigé), parents non modifiés :
- [`vex-go-4-binaire.sh`](../vex-go-4-binaire.sh) depuis `vex-go-binaire.sh` : 9 règles, 11 lignes changées, en-tête de 5 lignes.
  Artefact `17cc214b`, fichier `sample-app_1.0.0-4_amd64.deb` de sha256 `b87f58bd…` (`construction-go-4-pipeline.log`), binaire
  attendu `ce1a6502…` (A5 de `deb-go-4-analyse.log`), dossier `07d/vex-go-4-binaire`, `ORIG` = le parent direct.
- [`vex-go-4-brouillon-verif.sh`](../vex-go-4-brouillon-verif.sh) depuis `vex-go-brouillon-verif.sh` : 5 règles, 9 lignes changées,
  en-tête de 3 lignes. Brouillon `vex/sample-app-deb-17cc214b.json`, artefact `17cc214b`, dossier `07d/vex-go-4-brouillon-verif`.
- Relecture : `bash -n`, `diff` (11 et 9 lignes ôtées ; 16 et 12 ajoutées), 0 occurrence de `734e2abd` dans les deux copies.

**Non refaits, cités** : (d) fiches OSV (requête externe vers api.osv.dev : mêmes 5 identifiants, fiches lues le 27/11 sur accord,
[journal](vex-go-osv.log) ; un nouveau relevé demanderait un nouvel accord) ; (e) sources locales de chi v5.2.3
([journal](vex-go-sources.log) : ne mesure rien du deb, le module lié est le même).

| Id | Étape (journal) | Accord | Prédiction | Confiance |
|---|---|---|---|---|
| R9a | `vex-go-4-binaire.sh` (`vex-go-4-binaire.log`) | aucun (Zot en lecture anonyme, binaire lu jamais exécuté, aucune requête hors du PoC) | **28 cas, 0 écart** : scan signé en vigueur = celui de R8b (`e2c547ca…`, 2026-11-30T20:10:56Z), 5 identifiants, aucun hors chi ; gabarit : noms, alias et sous-composants = ceux du VEX chi de `f5e6bcb0`, produit `pkg:oci/sample-app-deb@sha256:17cc214b…` ; digest relu ; un seul fichier `sample-app_1.0.0-4_amd64.deb` de sha256 `b87f58bd…` ; binaire `ce1a6502…` ; go1.26.11, linux, chi v5.2.3 seul module `dep` ; 3 témoins ; paquet racine chi seul lié, 7 fichiers sources dont `mux.go` ; 0 `middleware`, `RealIP`, `ClientIPFromXFF`, `GetClientIP`, `RedirectSlashes`, `realip`, `/strip.go` | Haute ; **moyenne pour le cas du gabarit** : R8b n'a relevé que les identifiants et les décomptes, pas les alias, et la base de Grype a pu changer depuis le 27/11 (un alias ajouté serait un écart sur la base, pas sur le binaire) |
| R9b | brouillon de la session (`07a-sbom-grype/vex/sample-app-deb-17cc214b.json`) | aucun (fichier du dépôt) | Écrit par programme depuis le gabarit de R9a (noms, alias, produit, sous-composants à l'octet près) et le texte validé et signé de `734e2abd`, avec trois substitutions par énoncé, chacune vérifiée : paquet `1.0.0-3` → `1.0.0-4`, digest `734e2abd…` → `17cc214b…`, journal `vex-go-binaire.log, 2026-11-27` → `vex-go-4-binaire.log, <date de l'en-tête du journal de R9a>`. `@id` `…/vex/sample-app-deb/17cc214b` ; `author` et horodatages vides ; 0 occurrence de `734e2abd`, `1.0.0-3`, `2026-11-27`, `575fe339`, `f5e6bcb0`, `60f25f5c` | Haute |
| R9c | `vex-go-4-brouillon-verif.sh` (`vex-go-4-brouillon-verif.log`) | aucun (vrai Zot en lecture, rien signé) | **7 cas, 0 écart** : juge `7dde1a8ed457f254` reconstruit depuis HEAD ; brouillon tel quel refusé (code 1) ; copie témoin acceptée, exemption de 5 énoncés, 5 échéances ; `PUBLIES|0` dans `builds/vex/sample-app-deb` pour `17cc214b` ; `outil/` inchangé | Haute (juge : `outil/` inchangé depuis `a725fe3c`, Go de mise go1.24.7, relu ce jour) |

Ensuite, hors de ces prédictions : validation du brouillon par le propriétaire (texte entier), inscription de l'auteur, préalables de
`piece8-signer.sh` (empreinte neuve), puis une seule question pour la signature et le pod du scan manuel ; enfin `entrees-scan.sh
verif` (journal `-2`) pour lire dans Grafana les 5 entrées de nouveau écartées.

Réserve écrite d'avance : le VEX `575fe339` reste dans Zot (échéance 2026-12-27T09:36:37Z) sur `734e2abd`, qui n'est plus scanné
chaque jour ; sa place dans les KPI et le relevé est à traiter en R10.

## R9a et R9b : résultats (écrits à 2026-11-30T20:19:51Z)

- **R9a** : `vex-go-4-binaire.sh` lancé à 20:19:02Z, HEAD `07938fe8`, celui des prédictions ; [journal](vex-go-4-binaire.log) :
  **28 cas, 0 écart**. Un seul scan vérifié de `17cc214b`, celui de R8b (`e2c547ca…`) : le journal affiche son `scannedAt`
  (2026-11-30T20:10:52Z), la prédiction citait l'annotation `created` du manifeste (20:10:56Z), deux champs différents comme en R8a.
  5 identifiants, aucun hors chi ; gabarit égal au VEX chi de `f5e6bcb0` (forme `0c222a08dbe1b90c`) : **alias inchangés depuis le
  27/11**, le cas à confiance moyenne tient. Fichier `sample-app_1.0.0-4_amd64.deb` `b87f58bd…`, binaire `ce1a6502…`, go1.26.11,
  chi v5.2.3 seul, 7 fichiers sources, 0 `middleware` et 0 des cinq symboles. Gabarit gardé :
  [`vex-go-4-binaire-gabarit.json`](vex-go-4-binaire-gabarit.json) (sha256 `4ecbc52d00755c3d`). Dossier jetable effacé. **Tenue.**
- **R9b** : brouillon de la session, **non validé**,
  [`07a-sbom-grype/vex/sample-app-deb-17cc214b.json`](../../07a-sbom-grype/vex/sample-app-deb-17cc214b.json), sha256
  `a155473bf78f8338`. Écrit par programme depuis le brouillon validé de `734e2abd` (`189a268d5d0b9fc4`, relu dans `d889b58c`, empreinte
  vérifiée) : 4 règles à nombre exact (digest ×10, `@id` ×1, paquet `1.0.0-4` ×5, journal `vex-go-4-binaire.log, 2026-11-30` ×5 ; la
  date est lue dans l'en-tête du journal de R9a). Contrôles : forme (noms, alias, produits, sous-composants) égale au gabarit de R9a ;
  statuts et justifications inchangés ; `author` et horodatages vides ; 0 `734e2abd`, `1.0.0-3`, `2026-11-27`, `575fe339`,
  `f5e6bcb0`, `60f25f5c`, `10d475d0`, `07c-reconstruction` ; diff par mots : 11 lignes. **Tenue.** Suite : R9c.

## R9c : résultat (écrit à 2026-11-30T20:20:16Z)

`vex-go-4-brouillon-verif.sh` lancé à 20:19:57Z, HEAD `22232ded`, brouillon `a155473bf78f8338` ; [journal](vex-go-4-brouillon-verif.log) :
**7 cas, 0 écart**. Juge `7dde1a8ed457f254` (go1.24.7) ; brouillon tel quel refusé (`REFUS|énoncés non classables … 0/5`) ; copie
témoin acceptée, exemption de 5 énoncés (0 large), sujet `17cc214b`, 5 échéances à 30 jours ; `PUBLIES|0` dans
`builds/vex/sample-app-deb` pour `17cc214b` ; `outil/` inchangé. **Tenue.**

Suite : **validation du brouillon par le propriétaire** (texte entier des 5 `impact_statement`, auteur proposé « Ghislain LE MEUR »).
La validation ne vaut pas accord de signature. Après elle : inscription de l'auteur (seul champ écrit, empreinte neuve), prédiction
et passage des préalables de `piece8-signer.sh`, puis une question pour la signature et le pod du scan manuel.

**Additif (note de 2026-11-30T20:21:39Z) aux résultats de R9a à R9c**, sur avis du conseiller :
- « celui de R8b (`e2c547ca…`) » n'était pas lu dans le journal de R9a, qui dit « 1 scan vérifié » et donne un `scannedAt`. Relu en
  anonyme à cette heure : `builds/scan/sample-app-deb` a **un seul** referrer de `17cc214b`, `sha256:e2c547cad3d4aca8…`, créé à
  2026-11-30T20:10:56Z. La phrase est maintenant mesurée.
- Écart de méthode sur R9b : la prédiction disait « écrit depuis le gabarit, à l'octet près ». Le brouillon a été écrit depuis le texte
  validé `189a268d`, par substitutions, puis **comparé** au gabarit (noms, alias, produits, sous-composants, clés triées) : égal. Le
  résultat est le même, la voie ne l'est pas.
- R9c : dossier jetable `07d/vex-go-4-brouillon-verif` effacé ; 0 ligne jeton, token ni clé privée dans son journal (`grep`).

## R9 : validation du propriétaire et préalables de la signature (note de 2026-11-30T20:24:15Z)

**Validation**, verbatim : « Je valide » (message à 20:23:38Z), sur la question « Valides-tu le brouillon a155473b, avec l'auteur
« Ghislain LE MEUR » ? » (options « Je valide » et « À revoir »). Seul champ écrit : `author` = « Ghislain LE MEUR » (une ligne, diff
relu) ; document sha256 `77068ed4b59db59c`. Cette validation ne vaut pas accord de signature.

### R9f, préalables : prédiction, NON LANCÉE

`mise exec -- bash poc/bricks/07a-sbom-grype/piece8-signer.sh prealables poc/bricks/07a-sbom-grype/vex/sample-app-deb-17cc214b.json 77068ed4b59db59c`,
lecture seule, journal `07a-sbom-grype/resultats/piece8-signer-prealables-sample-app-deb-17cc214b.log` : image déduite du document
`builds/sample-app-deb@17cc214b…` ; document à l'empreinte attendue, horodatages vides ; `bao` vérifié ; mots de passe présents
(`test -s`) ; `poc-vex` authentifié sur `/v2/` (200) ; juge `7dde1a8e…` ; redirection vers `openbao-0` ouverte puis fermée sans
connexion ; copie horodatée acceptée ; aucun VEX publié sur `17cc214b`. **Bilan attendu : 10 cas, 0 écart** (comme pour `734e2abd`
le 27/11). Confiance : haute ; le mot de passe de `poc-vex` et la redirection n'ont pas été relus depuis le 27/11 (un écart serait
relevé, pas corrigé).

### R9f, préalables : résultat (écrit à 2026-11-30T20:25:10Z)

Lancé à 20:24:21Z, HEAD `7cae45c1` ; [journal](../../07a-sbom-grype/resultats/piece8-signer-prealables-sample-app-deb-17cc214b.log) :
**10 cas, 0 écart**, conforme. Copie horodatée acceptée (exemption de 5 énoncés, 0 large, 5 échéances au 2026-12-30T20:24:27Z) ;
`PUBLIES|0` pour `17cc214b` ; rien signé, document du dépôt inchangé (`77068ed4b59db59c`). **Tenue.**

### R9g, R9h, R9i : copie et prédictions, NON LANCÉES

[`vex-go-4-apres-scan.sh`](../vex-go-4-apres-scan.sh), copie de `vex-go-apres-scan.sh` (non modifié) par `copier.py` : 5 règles, 7 lignes
changées, en-tête de 3 lignes ; cible `17cc214b`, Job `scan-sample-app-deb-07d-vex4-<heure>` ; `bash -n`, 0 `734e2abd` ni `575fe339`.

| Id | Étape (journal) | Accord | Prédiction | Confiance |
|---|---|---|---|---|
| R9g | `ACCORD='<phrase>' mise exec -- bash poc/bricks/07a-sbom-grype/piece8-signer.sh signer poc/bricks/07a-sbom-grype/vex/sample-app-deb-17cc214b.json 77068ed4b59db59c` (`07a-sbom-grype/resultats/piece8-signer-signer-sample-app-deb-17cc214b.log`) | **nommé** (OpenBao « proprietaire », signature `hashivault://vex`, écriture dans le vrai Zot) | **15 cas, 0 écart** : préalables refaits ; document du dépôt horodaté (seuls les horodatages changent), accepté ; connexion `vex-signature`, 900 s ; signé et publié par `poc-vex` dans `builds/vex/sample-app-deb`, referrer de `17cc214b` (`44f86e53` de `60f25f5c` et `575fe339` de `734e2abd` y restent) ; révocation, redirection fermée ; relecture `PUBLIES|5`. Échéance : 30 jours après l'horodatage. Les `AVIS|renouvellement` de la relecture désignent le document lui-même (attendu, comme le 27/11) | Haute |
| R9h | `vex-go-4-apres-scan.sh` (`vex-go-4-apres-scan.log`) | **nommé** (pod dans le cluster : Job créé depuis le CronJob) | **6 cas, 0 écart** : Job réussi ; `VEX|1 énoncé(s) vérifié(s), 1 retenu(s), 0 rejeté(s)` ; **`SCAN|…17cc214b…, 5 vulnérabilités, 0 KEV, 5 écartée(s) par un VEX`** ; `PUBLIE|` ; ligne `SCAN|` du pod dans Loki (auditeur) ; tableau de `vex-gabarit.sh` : `écartées par un VEX 5`. Durée du Job relevée, non prédite (2 min 12 s le 26/11, 5 min 11 s le 27/11, 2 min 12 s en R8b) | Haute |
| R9i | `entrees-scan.sh verif` de la 07a (`entrees-scan-4-verif-2.log`, refusé s'il existe) | aucun (lecture par l'auditeur dans Grafana) | **7 OK, bilan tenu** : 44 séries ; deb : séries = jq sur le scan de R9h (`g=Medium 3`, `g=Unknown 2`, `vex g=Medium 3`, `vex g=Unknown 2`, correctif 5, `vex_documents 1`) ; 5 lignes du deb dans Loki pour ce scan, 1 document VEX ; `sample-app` : séries = jq. **Lancé seulement quand** `scan_entrees_scanne_timestamp_seconds` du deb, lu par l'auditeur, vaut le `scannedAt` du scan de R9h (timer `entrees-scan` toutes les 15 min, `OnUnitActiveSec=15min` ; aucun déclenchement par ssh) | Haute ; l'attente avant lancement : jusqu'à 15 min, plus l'intervalle de collecte de Prometheus |

Ordre imposé : R9g, puis R9h (le VEX doit être publié avant le scan), puis R9i. Une seule question au propriétaire pour R9g et R9h.

Réserves écrites d'avance :
- Si R9g est faite sans R9h, le prochain passage planifié (11:15 UTC le 01/12) appliquera le VEX ; R9i attendra ce passage.
- Le VEX `575fe339` reste sur `734e2abd` (échéance 2026-12-27) : R10.

## R9g : résultat (écrit à 2026-11-30T20:27:20Z)

Accord nommé du propriétaire « J'autorise les deux », verbatim (message à 20:26:24Z), sur la question « Autorises-tu R9g (signature
et publication du VEX dans Zot) puis R9h (pod du scan manuel) ? » (options « J'autorise les deux » et « La signature seulement »).

`piece8-signer.sh signer` lancé à 20:26:34Z, HEAD `1bd033d6` ;
[journal](../../07a-sbom-grype/resultats/piece8-signer-signer-sample-app-deb-17cc214b.log) : **15 cas, 0 écart**, conforme. Document
horodaté `2026-11-30T20:26:48Z` (seuls les horodatages ont changé : 12 lignes du diff, document et 5 énoncés ; sha256 `199d0134…`),
accepté ; connexion userpass « proprietaire » (`vex-signature`, 900 s) ; signé (`hashivault://vex`, bundle `bfa19291…`, énoncé signé
`913ee925…`) et **publié `builds/vex/sample-app-deb@sha256:5639b11104338a0a51c8f0248c578011a93fa9561abeeddf5f772a0fd188866c`,
referrer de `17cc214b`** ; révocation, redirection fermée ; relecture `PUBLIES|5`. Échéance : 2026-12-30T20:26:48Z. Les 5
`AVIS|renouvellement` de la relecture désignent le document lui-même, déjà publié (attendu). 0 ligne jeton, token ni clé privée dans
le journal (`grep`). **Tenue.**

## R9h : résultat (écrit à 2026-11-30T20:34:05Z)

Même accord « J'autorise les deux ». `vex-go-4-apres-scan.sh` lancé à 20:27:05Z, HEAD `1bd033d6` (avant le commit de R9g, qui ne
change aucun script) ; [journal](vex-go-4-apres-scan.log) : **6 cas, 0 écart**, conforme. Job `scan-sample-app-deb-07d-vex4-202705`
réussi (20:27:05Z à 20:33:07Z, 6 min 2 s, cause de la durée non mesurée) ; `VEX|1 énoncé(s) vérifié(s), 1 retenu(s), 0 rejeté(s)` ;
**`SCAN|…17cc214b…, 5 vulnérabilités, 0 KEV, 5 écartée(s) par un VEX`** ; scan publié
`builds/scan/sample-app-deb@sha256:dc00b45be3c7f683f701699a6120c7ab9e7d8714a3cd7f00022445c8d1e35e4b`, referrer de `17cc214b` ; ligne
`SCAN|` visible dans Loki par l'auditeur ; tableau : 5 écartées, chacune `not_affected (2026-11-30T20:26:48Z)`. **Tenue.**

**Additif (même note) : R9i demande un accord, R8e aussi en avait besoin.** `entrees-scan.sh verif` (07a, `etape_verif`) appelle
`scans_en_place`, qui lit `systemctl show -p Environment fraicheur-scan.service` **par ssh** sur sc-stockage (lecture seule, sans sudo).
La colonne « Accord : aucun » de R9i est donc fausse : ce ssh demande l'accord du propriétaire. Pour R8e, classée de même « aucun »,
le ssh a eu lieu dans le même tour que R8c-R8d, couverts par l'accord « J'autorise les deux » sur sc-stockage ; le classement de la
carte était néanmoins faux. La lecture de Prometheus et de Loki, elle, passe par Grafana (auditeur), sans ssh.

## R9i : résultat (écrit à 2026-11-30T20:42:42Z)

Accord du propriétaire « J'autorise le ssh », verbatim (message à 20:34:43Z), sur la question « Autorises-tu le ssh en lecture seule sur
sc-stockage pour R9i ? » (options « J'autorise le ssh » et « Sans ssh »).

Porte, lue par l'auditeur dans Grafana sans ssh, toutes les 30 s : `scan_entrees_scanne_timestamp_seconds` du deb = 1796070775, le
`scannedAt` de `dc00b45b` (2026-11-30T20:32:55Z, relu dans l'énoncé), vu à 20:42:13Z, avec `scan_vex_documents` 1 et
`scan_entrees_vex` Medium 3, Unknown 2. `entrees-scan.sh verif` lancé à 20:42:19Z, HEAD `9876a5b6` ;
[journal](entrees-scan-4-verif-2.log) (une ligne d'en-tête ajoutée : heure, HEAD, accord) : **7 OK, bilan tenu**. 44 séries ; deb :
séries = jq (`g=Medium 3`, `g=Unknown 2`, `vex g=Medium 3`, `vex g=Unknown 2`, correctif 5, `vex_documents 1`), 5 lignes dans Loki
pour ce scan, 1 document VEX ; `sample-app` : séries = jq, 5 lignes, 1 document VEX. **Tenue.**

**R9 : fait.** Le deb en service `17cc214b` a son VEX chi signé (`5639b111`, échéance 2026-12-30T20:26:48Z) ; le scan `dc00b45b`
écarte ses 5 entrées, et Grafana les montre écartées. Toutes les étapes à 0 écart. Restent : R10 (relevé, `dates-git.tsv`, pose,
Grafana ; `575fe339` sur `734e2abd`), puis l'étape 9.

## R10 : préparé à sec, prédictions (note de 2026-11-30T20:54:02Z), NON LANCÉES

Prédictions dans la 20 : [e17-predictions.md](../../20-kpi/resultats/e17-predictions.md), sur la procédure d'e16 (27/11, `734e2abd`).
- **Mesuré avant** ([e17-grafana-avant.log](../../20-kpi/resultats/e17-grafana-avant.log)) : Grafana voit déjà `17cc214b` dans tous
  les KPI, sauf le relevé des dates. `kpi_pins_non_releves` vaut 2 pour `17cc214b` : sa pipeline `8ca3739a` et son packaging `d4b7f14c`.
- **R1-R5 sans accord et sans ssh** : relevé des dates écrit puis vérifié, `essai-rejeu.sh`, `kpi-pose.sh sec`, `releve-zot.sh`. Ce
  dernier reçoit 4 cas pour `17cc214b`, et `734e2abd` est requalifié : troisième digest du deb, VSA à 0 pour de bon. Attendu : 21 cas,
  0 écart.
- **R6 (pose sur sc-stockage, sudo et ssh) et R7 (lecture dans Grafana)** : sur accord nommé.
- **Correction** de l'additif R7 du 27/11 : la 20 ne relève pas `signes/**` (ligne `HORS`, comme le 27/11). Les deux objets neufs et
  leurs attestations de lien ont été lus en R7. R10 ne les relit pas.
- **Réserve** : le VEX `575fe339` de `734e2abd` reste, comme celui de `60f25f5c` ; le retirer ou le renouveler serait un choix du
  propriétaire.

## R10, R1 à R5 : résultats (écrits à 2026-11-30T21:00:12Z)

Toutes conformes, sans accord ni ssh ([détail](../../20-kpi/resultats/e17-predictions.md)) : relevé des dates écrit (34 pins,
`c7511f14`, commit `583fe414`) puis vérifié ; `essai-rejeu.sh` 12 cas, 0 écart ; `kpi-pose.sh sec` tenu ; `releve-zot.sh` **21 cas,
0 écart**, dont les 4 cas neufs de `17cc214b`. Restent R6 (pose) et R7 (Grafana), sur accord nommé.

## R10, R6 et R7 : résultats (écrits à 2026-11-30T21:05:13Z)

Sur l'accord « J'autorise la pose » (21:03:44Z) : pose tenue (18 OK, 0 KO), puis lecture dans Grafana conforme. `kpi_pins_non_releves`
de `17cc214b` passe de 2 à 0, et ses deux pins sont datés ([détail](../../20-kpi/resultats/e17-predictions.md)).

**R10 : fait. La cascade R0-R10 de la révision 1.0.0-4 est terminée**, toutes les étapes à 0 écart. Le deb 1.0.0-4 `17cc214b` est
en service : construit, porte jouée, signé en OpenPGP, scanné chaque jour, couvert par son VEX chi et relevé dans les KPI.
Réserves : le VEX `575fe339` de `734e2abd` reste dans Zot jusqu'au 27/12 (choix du propriétaire s'il faut agir) ; `ed471138` (e16).
Suite : étape 9 (rejeu de la 10 et VSA sur `17cc214b`), puis la clôture.
