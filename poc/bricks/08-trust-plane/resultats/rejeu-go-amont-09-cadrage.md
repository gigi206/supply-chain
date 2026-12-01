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
