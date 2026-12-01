# Rejeu de zéro « go-amont » : la 09 intégrée au rejeu, cadrage (2026-12-01T20:56:07Z)

**Choix du propriétaire**, verbatim, à 2026-12-01T20:51:59Z (journal de la session) : « L'intégrer au rejeu ». La question était :
« Que fait-on de la 09 : l'intégrer au rejeu, ou la refaire à la main ? ». Ce choix ne vaut pas accord pour créer la clé Transit
`lien`, la politique ou le secret, ni pour signer, écrire dans `signes/**` ou employer le jeton root (même en lecture) : chacun de ces
actes reste sur accord nommé. Ce tour prépare à sec.

## Ce que la 09 recrée, et ce qui existe déjà

| Élément | Après le rejeu | Source |
|---|---|---|
| Compte Zot `poc-lien` (`signes/**`, par digest, sans tag) | **présent** : ligne htpasswd « hash fourni par la brique 09 » posée par `stockage.sh` | journaux `rejeu-go-amont-1*.log` |
| Clé Transit `lien`, politique `lien-signature`, secret lien (72 h) | absents (OpenBao neuf) ; non relevé dans le cluster | conséquences attendues du rejeu (prédictions, l. 113) |
| Dépôt apt signé par la clé OpenPGP du PoC | à refaire ; la clé du PoC est sur l'hôte (`09/secrets`, jamais listé) | `openpgp-go-4.sh` |
| `signes/sample-app-deb`, `signes/depot-apt` et leurs attestations de lien | **absents** de Zot | passage `-6` de `releve-zot.sh` |

## Méthode : étapes neuves du script frère, variantes par le texte

Comme les étapes B11, B12 et B14, les scripts de la 07d (`openbao-lien-go.sh`, `openpgp-go-4.sh`, `signes-go-4.sh`,
`lien-go-4.py`) ne sont ni modifiés ni lancés tels quels : `rejeu-bloc.sh` en tire des variantes dans `$TD/variantes`, par des
remplacements littéraux comptés (`remplacer_texte`). Huit étapes neuves, dans cet ordre, après `porte` :

| Étape | Variante de | Acte | Accord |
|---|---|---|---|
| `lien_cle` | `openbao-lien-go.sh cle_lien` | clé Transit `lien` créée (jeton root par `kubectl exec`) | nommé |
| `lien_acces` | `openbao-lien-go.sh acces_lien` | politique `lien-signature`, secret lien 72 h, essais | nommé |
| `openpgp_prealables` | `openpgp-go-4.sh prealables` | lecture anonyme du deb `17cc214b` | aucun |
| `openpgp_signer` | `openpgp-go-4.sh signer` | signature OpenPGP par la clé du PoC (hôte, sans réseau) | nommé |
| `signes_construire` | `signes-go-4.sh construire` | layout `depot-apt`, hôte, sans réseau | aucun |
| `signes_publier` | `signes-go-4.sh publier` | écritures définitives dans `signes/**` (`poc-lien`) | nommé |
| `signes_attester` | `signes-go-4.sh attester` | deux signatures `hashivault://lien` | nommé |
| `signes_verifier` | `signes-go-4.sh verifier` | lecture anonyme, témoin de clé jetable | aucun |

**Ce qui empêche de rejouer la 07d telle quelle, et le remplacement prévu**
- Restes sur l'hôte : `acces_lien` refuse si le secret de `07d/secrets` existe, et `absent()` refuse les dossiers `openpgp-go-4*` et
  `signes-go-4` existants. `07d/secrets` n'est ni lu, ni listé, ni effacé. Tout est redirigé vers le TAG :
  - travail sous `$TD` ;
  - journaux et clé publique `lien-cle-publique.pem` sous `$RB` ;
  - secret lien dans un dossier neuf `~/.cache/supply-chain-poc/07d/secrets-rejeu-<TAG>`, ajouté à la liste des dossiers jamais lus.
- Attendus en dur :
  - `SPKI_LIEN` sera relu dans le journal `cle_lien` du TAG ;
  - l'échéance du secret est déjà relue dans le journal `acces_lien` (`fin_lien`, sur `$R` redirigé) ;
  - `CHAINS_REF=ec784132` sera remplacé : la clé de Chains de l'arbre de travail (réécrite par le rejeu, non commitée) sera
    comparée à celle que la porte (B14) a employée dans ce TAG. C'est une réserve : le contrôle d'origine portait sur un commit.
- `lien-go-4.py` : la variante doit changer `H09` (calculé depuis son propre dossier), `O4`, et les deux journaux relus
  (`construction-go-4-pipeline.log` → `rejeu-bloc-<TAG>/deb.log`, mêmes lignes E3 `s6-07d-deb4-N` mesurées dans `go-amont-3` ;
  `openpgp-go-4-signer.log` → journal de la variante dans `$RB`).
- Fenêtre : `publier` et `attester` refusent d'écrire de 23:30 à 08:00 UTC. Dans un rejeu, l'arrêt est une reprise.

**Valeurs prédites et valeurs mesurées**
- Prédites depuis git : `signes/sample-app-deb@17cc214b…` (copie du manifeste non signé), deb `b87f58bd…`, deux PipelineRuns
  E3 du deb.
- Mesurées, jamais prédites : SPKI de la nouvelle clé `lien` ; digests d'`InRelease`, `Release.gpg` et `signes/depot-apt`. La
  signature OpenPGP porte une date : `98797f91` ne reviendra pas. La chaîne est jugée (`verifier`), puis le digest est relevé.

## Garde dans `rejeu.sh`

`REJOUER_09=1`, sur le modèle de `POUSSER_VSA=1`, avec `TAG_07D` et `ACCORD`. Sans la variable, le rejeu imprime une ligne
visible « 09 (clé lien, OpenPGP, signes/**) : sautée (REJOUER_09=1 absent : accord du propriétaire à chaque signature) », jamais
un saut silencieux.

## Bancs hors ligne, avant toute question

- `openbao-lien-go-banc.sh` et `signes-go-4-banc.sh`, copiés dans un dossier jetable et pointés sur les variantes (faux
  kubectl, faux bao, faux Zot, faux cosign).
- `openpgp-go-4.sh repetition` sur la variante : clé jetable, hôte seul, sans réseau.
- Un banc du texte des variantes (remplacements comptés, syntaxe, restes des valeurs du 26/11 et du 27/11), comme
  `rejeu-go-amont-b12b-banc.sh`.

## Exécution après la préparation

Remettre `signes/**` en service maintenant est une décision séparée de l'intégration. Elle sera posée par une question qui nomme
chaque acte : clé Transit et politique, signature OpenPGP, écritures dans `signes/**`, deux signatures `lien`, commit de la clé
publique neuve.

## Estimation

Poste « Après » de l'estimation révisée (4 h) : la 09 n'y était pas détaillée. Pour cette pièce : préparation à sec 3 h,
exécution 1 h, sur accord. Somme des tranches de la carte avant ce cadrage : 5 h 15 min 28 s, plus la tranche « Pousse », pour
22 h estimées et un seuil de 26 h.

## Code écrit et banc, prédiction (2026-12-01T21:01:28Z), NON LANCÉ

**Écrit** : `07d-deb-go126/rejeu-bloc.sh` (+79 lignes : en-tête, `S09`, `REPRIS` étendu aux 4 scripts de la 07d, fonctions
`variante_openbao`, `variante_openpgp`, `variante_lien_py`, `variante_signes`, 8 étapes, liste `E`) ; `08-trust-plane/rejeu.sh`
(bloc `REJOUER_09`, usage). `bash -n` et `shellcheck` : 0 pour `rejeu-bloc.sh`, 0 au niveau warning pour `rejeu.sh` (le
SC1091 de `distro.sh`, de niveau info, existait avant).

**Banc** : [`rejeu-go-amont-09-banc.sh`](rejeu-go-amont-09-banc.sh), journal `rejeu-go-amont-09-banc.log`. Hôte seul, sauf la
lecture anonyme de Zot par `prealables` (D1). Ni cluster, ni OpenBao, ni clé du PoC, ni écriture dans Zot.

| Cas | Attendu | Confiance |
|---|---|---|
| A0 à A14 | variantes : 4/4 lignes changées pour openbao, openpgp et `lien-go-4.py`, 8/8 pour signes ; chemins sur le dossier du banc ; aucun reste de `"$CHAINS_REF`, de `b253b5ca` ni de `S7=$HOME` ; refus sans journal `cle_lien` ; `deb.log` de `go-amont-3` relu par la variante : `17cc214b1e0f`, `b87f58bde5308977` | haute |
| B1 à B5 | bloc `REJOUER_09=1` : les 8 étapes dans l'ordre ; sans la variable : une ligne « sautée » ; liste `E` ; bloc placé entre `POUSSER_VSA` et le bloc 05 ; `shellcheck -S warning` : 0 ligne | haute |
| C1, C2 | banc d'`openbao-lien-go.sh` rejoué sur la variante : « bilan : 33 OK, 0 KO », comme le 26/11 (en mode banc, les chemins redirigés sont remplacés par ceux du banc : C juge que la variante n'est pas cassée, A juge les chemins) | haute |
| D1 à D4 | variante d'`openpgp-go-4.sh` : `prealables` 11 OK et 0 KO, deb `b87f58bd` sous le dossier du banc ; `repetition` 66 OK et 0 KO, comme le 27/11 | moyenne (Zot, unshare) |
| E1 | banc de `signes-go-4.sh` rejoué sur la variante : « bilan : 24 OK, 0 KO », comme le 27/11 | moyenne (ligne `m=` de `chains` changée) |

**Total attendu : 27 OK, 0 KO.** Sur un écart : relevé, rien n'est corrigé avant d'en comprendre la cause, et un nouveau passage
prend un nouveau journal (`-2`).

## Résultat du banc (note de 2026-12-01T21:02:16Z)

Code et prédiction commités en `cffbcb77`. Banc lancé de 2026-12-01T21:01:37Z, HEAD `cffbcb77` ;
[journal](rejeu-go-amont-09-banc.log) : **27 OK, 0 KO, conforme à la prédiction**, y compris D (prealables 11 OK, repetition
66 OK, comme le 27/11) et E (banc de `signes-go-4.sh` : 24 OK, comme le 27/11). Rien n'a été écrit hors du dossier du banc
(`git status` : seul le journal du banc). Dossier du banc effacé, en partie depuis l'espace de noms de la répétition (dossiers
d'apt créés sous un uid de l'espace de noms), comme la 07d.

**L'intégration est prête à sec.** Rien n'est lancé contre le cluster, OpenBao ou Zot en écriture. Remettre `signes/**` en
service maintenant demande l'accord nommé du propriétaire pour chacun de ces actes : clé Transit `lien`, politique
`lien-signature` et secret lien ; signature OpenPGP du dépôt apt par la clé du PoC ; écritures définitives dans
`signes/sample-app-deb` et `signes/depot-apt` ; deux signatures `hashivault://lien` ; puis commit de la clé publique `lien` neuve.

## Complément sur avis du conseiller (2026-12-01T21:07:52Z)

Le cadrage et le résultat du banc ci-dessus ne sont pas réécrits.

**Défaut corrigé dans `rejeu-bloc.sh` : `set -e`.** Le banc tournait sans `-e`, le script frère avec. Mesuré sur l'hôte : sous
`set -euo pipefail`, l'affectation `s=$(sed … journal absent)` de `variante_signes` arrête le script en silence (code 2), sans la
ligne `KO` attendue. A1 jugeait donc un message que le vrai script n'aurait jamais écrit. Corrigé par `|| true` ; le banc joue
désormais les variantes sous `set -euo pipefail` (passage `-2`).

**Clé de Chains : correction du cadrage.** Le cadrage annonçait une comparaison à la clé employée par la porte (B14). Le code
écrit compare le fichier de l'arbre à lui-même : la ligne « OK clé publique de Chains » de la variante ne peut pas échouer. Le
seul contrôle réel est `cosign verify-attestation` des enveloppes de Chains avec cette clé (fonction `chains`). C'est une
réserve, et la formulation du cadrage venait d'un avis mal relu.

**Ancienne clé publique `lien`.** `07d-deb-go126/resultats/lien-cle-publique.pem` (SPKI `b253b5ca…`, 26/11) reste dans git. Elle ne
correspond plus à aucune clé d'OpenBao. Lecteurs (`git grep`, hors journaux) : `openbao-lien-go.sh`, `signes-go.sh` et
`signes-go-4.sh` de la 07d, par `$R` ; les variantes du rejeu lisent `$RB/lien-cle-publique.pem`. Aucun lecteur en service : la
porte ne juge pas l'attestation de lien (réserve de la 09).

**Reprise : non outillée.** C'est une réserve, et elle sera dite dans la question.
- `rejeu-bloc.sh` refuse une étape dont le journal existe.
- Un TAG neuf n'a ni `deb.log` ni journal `cle_lien`. La reprise du 01/12 (`go-amont-4`, à `scan_periodique`) n'a pas `deb.log`
  (mesuré : 13 fichiers, aucun `deb.log`).
- OpenBao refuse une clé `lien` ou une politique `lien-signature` déjà présentes, et `attester` refuse un referrer de lien déjà
  posé. Les écritures dans `signes/**` sont définitives.
- Un arrêt en cours de 09 laisse donc un état que seule une intervention à la main, sur accord, peut lever : clé Transit
  (`deletion_allowed` faux), politique, dossiers de travail, journaux du TAG.
- Pour une exécution maintenant, le TAG est `go-amont-3` : il porte `entree.log` et `deb.log`. Son dossier de travail existe
  (`variantes/` et les produits du bloc) ; `openpgp-go-4/` et `signes-go-4/` y sont absents.

**Contrôle d'avant commit.** `tools/secrets-depot.sh` cherchait le secret `lien` de la 09 (`09/secrets`), mais ni celui de la 07d
(`07d/secrets`, 26/11), ni celui d'un TAG du rejeu. Jusqu'ici, seul le contrôle K5 des scripts le gardait. Ajout de ces fichiers
nommés (`07d/secrets/openbao-lien.secret`, `07d/secrets-rejeu-*/openbao-lien.secret`). Mesuré : 56 motifs au lieu de 55, 0 secret
trouvé. `08-trust-plane/fuites.sh` (recherche dans Loki) n'a pas été modifié : c'est une réserve.

**Bancs de non-régression, prédiction** (journaux neufs) :

| Banc | Journal | Attendu |
|---|---|---|
| la 09 | `rejeu-go-amont-09-banc-2.log` | 27 OK, 0 KO (A1 sous `set -e`) |
| script frère | `rejeu-go-amont-bloc-banc-4.log` (`PASSAGE=4`) | 30 OK, 1 KO, comme au passage 3 : G2 garde son défaut de troncature (`cut -c1-30` sur des caractères accentués). A1 égal à HEAD ; A3 : 0 pour les 13 scripts de `REPRIS` ; G1 : `entree` réellement jouée sous `banc-bloc-4`, code 0, 0 KO, avec 4 contrôles de plus (scripts repris) |
| branchement | `rejeu-go-amont-branchement-banc-2.log` (`PASSAGE=2`, additif daté) | 46 OK, 0 KO : les 38 du passage 1, plus Z4, N13, S5 et les 5 cas de R9 |

## Banc de la 09, passage 2, et écart du banc du script frère, passage 4 (note de 2026-12-01T21:09:06Z)

- **la 09, passage `-2`** ([journal](rejeu-go-amont-09-banc-2.log), 21:08:03Z, HEAD `bebf3013`) : **27 OK, 0 KO, conforme** ; A1
  tient sous `set -euo pipefail`. Dossier du banc effacé.
- **script frère, passage 4** ([journal](rejeu-go-amont-bloc-banc-4.log), 21:08:22Z) : **28 OK, 3 KO, ÉCART** à la prédiction
  (30 OK, 1 KO). G2 est le KO attendu. Les deux autres sont V2 (`variante_s6a`, code 1) et V3 (diff avec la référence B12 :
  `3 3 0` au lieu de `2 2 2`).
  - Cause, lue dans le code du banc : sa liste de constantes chargées (`affectations`, l. 80) n'a pas `DEB_FICHIER_SHA`.
    `variante_s6a` l'emploie depuis la correction `83af77b4` (19:46Z, banc `b12b`), faite pendant le rejeu, après le passage 3.
    Sous `set -u`, la variante s'arrête, et la référence de V3 n'a pas les deux remplacements du deb.
  - L'écart vient de cette correction, pas de la 09 : A1, A3, G1 et les autres groupes sont conformes, et `entree` a tourné
    sous `banc-bloc-4` (code 0, 0 KO).
  - Additif daté du banc (passage 5) : `DEB_FICHIER_SHA` chargée ; référence de V3 = variante B12 plus les remplacements de `b12b`.
  - **Prédiction du passage 5** : 30 OK, 1 KO (G2 seul) ; V2 code 0 ; V3 `2 2 2`.

## Bancs de non-régression : résultats (note de 2026-12-01T21:09:41Z)

- **script frère, passage 5** ([journal](rejeu-go-amont-bloc-banc-5.log), 21:09:17Z, HEAD `24a982f6`) : **30 OK, 1 KO, conforme**
  (G2 seul, défaut de troncature connu) ; V2 code 0, V3 `2 2 2`.
- **branchement, passage 2** ([journal](rejeu-go-amont-branchement-banc-2.log), 21:09:19Z) : **46 OK, 0 KO, conforme** : liste `E` à
  28 étapes ; sans `REJOUER_09`, mêmes appels qu'au passage 1 et une ligne de saut de la 09 ; avec `REJOUER_09=1`, les 28 étapes
  dans l'ordre, la 09 après `porte` et avant M5b.

**L'intégration de la 09 au rejeu est tenue à sec.** Restent, chacun sur accord nommé : l'exécution maintenant sous `go-amont-3`
(clé Transit et politique, signature OpenPGP, écritures dans `signes/**`, deux signatures `lien`, commit de la clé publique),
avec la réserve d'une reprise non outillée et le refus d'écrire dans Zot de 23:30 à 08:00 UTC.

## Exécution sous `go-amont-3` : prédiction (2026-12-01T21:11:25Z), NON LANCÉE

**Accord nommé du propriétaire**, verbatim, à 2026-12-01T21:10:54Z (journal de la session) : « Lance la 09 ». La question
nommait chaque acte : clé Transit `lien`, politique et secret ; signature OpenPGP par la clé du PoC ; écritures définitives dans
`signes/sample-app-deb` et `signes/depot-apt` ; deux signatures `lien` ; commit de la clé publique neuve ; avec la réserve d'une
reprise non outillée et le refus d'écrire de 23:30 à 08:00 UTC.

Commande, une étape par appel, arrêt au premier échec :
`TAG=go-amont-3 ACCORD='Lance la 09' DISTRO=rke2 mise exec -- poc/bricks/07d-deb-go126/rejeu-bloc.sh <étape>`.
Journaux : `07d-deb-go126/resultats/rejeu-bloc-go-amont-3/<étape>.log` (enveloppe) et les journaux des variantes à côté. `chrono.tsv`
du TAG reçoit des lignes en fin de fichier : c'est le seul fichier déjà commité qui change.

| Étape | Attendu | Source | Confiance |
|---|---|---|---|
| `lien_cle` | 7 OK, 0 KO ; clés Transit avant : `chains`, `scanner`, `tsa`, `vex` ; seule différence : `lien` ajoutée ; clé publique `$RB/lien-cle-publique.pem`, SPKI mesurée | `openbao-lien-go-cle_lien.log` (26/11) | moyenne (liste des clés après le rejeu non relevée) |
| `lien_acces` | 25 OK, 0 KO : politique relue égale au fichier, secret 72 h, 11 essais conformes, signature vérifiée par openssl | `openbao-lien-go-acces_lien.log` | haute |
| `openpgp_prealables` | 11 OK, 0 KO ; deb `b87f58bd` tiré de `17cc214b` | `openpgp-go-4-prealables.log`, banc D1 | haute |
| `openpgp_signer` | 63 OK, 0 KO ; clé `C0658591BCF03A86` ; `InRelease`, `Release.gpg` neufs (mesurés) | `openpgp-go-4-signer.log` | haute |
| `signes_construire` | 14 OK, 0 KO ; layout `depot-apt` à 6 membres, digest mesuré, seconde construction égale | `signes-go-4-construire.log` | haute |
| `signes_publier` | 15 OK, 0 KO ; `signes/sample-app-deb@17cc214b…` et `signes/depot-apt@<mesuré>` poussés par `poc-lien`, relus en anonyme, sans tag | `signes-go-4-publier.log` | moyenne (premier emploi de `poc-lien` sur le Zot reconstruit) |
| `signes_attester` | 26 OK, 0 KO ; une attestation de lien par objet ; SPKI = celle de `lien_cle` | `signes-go-4-attester.log` | moyenne (redirection de port vers l'OpenBao neuf) |
| `signes_verifier` | 20 OK, 0 KO ; contrôle indépendant ACCEPTÉ pour les deux ; témoins de clé jetable refusés | `signes-go-4-verifier.log` | haute |

Ensuite, `releve-zot.sh` n'est pas relancé (il ne relève `signes/**` que sur une ligne `HORS`). Sur un KO : arrêt, rien n'est
retenté, l'état est relevé et la suite revient au propriétaire (réserve de reprise ci-dessus).

## Exécution sous `go-amont-3` : résultat (note de 2026-12-01T21:13:03Z)

Prédiction commitée en `8b3bccf5`. Les 8 étapes ont tourné de 2026-12-01T21:11:34Z à 21:12:31Z (bornes des journaux), HEAD
`8b3bccf5`, avec l'accord recopié « Lance la 09 ». Journaux dans
[`rejeu-bloc-go-amont-3/`](../../07d-deb-go126/resultats/rejeu-bloc-go-amont-3/).

| Étape | Obtenu | Verdict |
|---|---|---|
| `lien_cle` | 7 OK, 0 KO ; avant : `chains`, `scanner`, `tsa`, `vex` ; seule différence : `lien` ajoutée ; SPKI `813fa149af37d62a…` | conforme |
| `lien_acces` | 25 OK, 0 KO ; politique relue (`ca399363e749d211`), secret 72 h jusqu'au 2026-12-04T21:11:46Z, 11 essais conformes, signature vérifiée par openssl | conforme |
| `openpgp_prealables` | 11 OK, 0 KO ; deb `b87f58bd` tiré de `17cc214b` | conforme |
| `openpgp_signer` | 63 OK, 0 KO ; clé `C0658591BCF03A86` ; ligne `outils :` égale à celle du 27/11 ; `InRelease` `7447270e…`, `Release.gpg` `9f08a605…` | conforme |
| `signes_construire` | 14 OK, 0 KO ; `depot-apt` `sha256:23eca7d8…`, 6 membres, seconde construction égale | conforme |
| `signes_publier` | 15 OK, 0 KO ; `signes/sample-app-deb@17cc214b…` et `signes/depot-apt@23eca7d8…` relus en anonyme, sans tag | conforme |
| `signes_attester` | 26 OK, 0 KO ; provenance de Chains : 8 enveloppes ; une attestation de lien par objet ; redirection fermée | conforme |
| `signes_verifier` | 20 OK, 0 KO ; contrôle indépendant ACCEPTÉ (deb 17 contrôles, dépôt apt 23) ; témoins de clé jetable refusés | conforme |

**8 étapes sur 8 conformes, 0 KO. La 09 est remise en service** : `signes/**` et ses attestations de lien sont dans Zot, signés par
la clé `lien` neuve.

Constats :
- La clé de Chains employée (`815d0fbe…`) est celle commitée en `752d2902`. La réserve « non comparée à un commit » vaut pour un
  rejeu futur, pas pour ce passage.
- Le libellé « secret lien écrit dans 07d/secrets » de `lien_acces` est du texte repris du script d'origine. Le fichier est dans
  `07d/secrets-rejeu-go-amont-3`, que la session ne lit pas.
- `chrono.tsv` du TAG a reçu ses lignes en fin de fichier, comme prévu.
- Dossiers de vérification effacés par chemins littéraux, en partie depuis l'espace de noms. Le dépôt signé
  (`openpgp-go-4/signer`) est gardé sous le dossier de travail du TAG, comme en 07d.
- Clé publique `lien-cle-publique.pem` (`PUBLIC KEY`, aucun bloc privé) commitée avec les journaux, comme prévu par l'accord.

## Relecture dans Grafana, prédiction (2026-12-01T21:15:11Z), NON LANCÉE

`07d-deb-go126/releve-grafana-etape7.sh` (26/11) rejoué tel quel : lecture seule par le compte auditeur, ni ssh ni écriture.
Journal : `rejeu-bloc-go-amont-3/releve-grafana-09.log`. Référence : `07d-deb-go126/resultats/releve-grafana-etape7.log` (26/11).

| Cas | Attendu | Confiance |
|---|---|---|
| G1 | Loki, 3 h : au moins une ligne pour `signes/sample-app-deb`, `signes/depot-apt` et `poc-lien` (journal de Zot, `loki.source.journal.journal`) | haute |
| G2 | Loki, 3 h : aucune ligne pour `transit/keys/lien` ni `lien-signature`, comme le 26/11 (l'audit d'OpenBao ne cite pas ces chemins dans Loki) | moyenne |
| G3 | alertes actives : 0 | moyenne (non relevé depuis la pose e18) |

## Relecture dans Grafana et complément sur avis du conseiller (note de 2026-12-01T21:15:48Z)

- **Grafana** ([journal](../../07d-deb-go126/resultats/rejeu-bloc-go-amont-3/releve-grafana-09.log), lu à 2026-12-01T21:15:17Z, HEAD
  `748b32a1`) : **G1 à G3 conformes**. Loki, 3 h : 45 lignes pour `signes/sample-app-deb`, 45 pour `signes/depot-apt`, 68 pour
  `poc-lien` ; aucune pour `transit/keys/lien` ni `lien-signature`, comme le 26/11 ; 0 alerte active.
- **Ce qui est démontré.** Les variantes ont tourné pour de vrai, une étape par appel du script frère. La branche
  `REJOUER_09=1` de `rejeu.sh` n'a été éprouvée que par le banc (branchement, passage 2), comme une reprise de la 09.
- **`fuites.sh` : réserve concrète.** Un secret `lien` vivant, valable jusqu'au 2026-12-04T21:11:46Z, n'est pas cherché dans Loki
  par `08-trust-plane/fuites.sh` : seuls ses journaux (K5) et `tools/secrets-depot.sh` le cherchent. `fuites.sh` n'a pas été lancé.
- **En-tête de `rejeu-bloc.sh`** : il dit encore « PAS ENCORE LANCÉ ». Il n'est pas corrigé : la modification changerait l'empreinte
  jugée par le banc du script frère (passage 5).
- **ADR 0003** : additif daté (nouvelle clé `lien`, SPKI `813fa149…` ; `b253b5ca…` périmée). `docs/03` : parenthèse corrigée et
  phrase « non rejouée contre le cluster » retirée.
