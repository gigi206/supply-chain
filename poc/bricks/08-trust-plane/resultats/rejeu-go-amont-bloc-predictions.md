# Rejeu de zéro « go-amont », banc du script frère `rejeu-bloc.sh`, prédictions (2026-12-01T12:55:52Z)

Le script frère `07d-deb-go126/rejeu-bloc.sh` est écrit à sec (`1c9ff5ef`) et n'a jamais été lancé. Ce banc le confronte aux
bancs déjà tenus, sur l'hôte seul : ni cluster, ni Zot, ni VM. Un seul passage. Script :
[rejeu-go-amont-bloc-banc.sh](rejeu-go-amont-bloc-banc.sh). Journal : `rejeu-go-amont-bloc-banc.log`, jamais réécrit. Le
dossier `~/.cache/supply-chain-poc/rejeu-go-amont/bloc-banc` est effacé à la fin.

## Pourquoi

Les bancs B4 à B14 ont tenu chaque étape à sec, mais sur leur propre copie du texte. Le script frère refait ces extractions
et ces variantes lui-même. Il ajoute aussi la redirection des chemins et l'extension du contrôle réseau aux tâches du deb, que
les bancs ne couvraient pas. Le banc vérifie que ce que le script produirait est bien ce que les bancs ont tenu. L'étape
`entree` ne touche que l'hôte : elle est jouée réellement, sous le TAG `banc-bloc-1`. Son journal s'écrit sous
`07d-deb-go126/resultats/rejeu-bloc-banc-bloc-1/`.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (4) | entrées | `rejeu-bloc.sh` égal à HEAD ; shellcheck sans avis ; scripts repris sans modification ; 5 témoins de la 07d aux empreintes des bancs B7, B8, B10 |
| R (3) | réseau | `charger_reseau` en succès ; les 5 triplets tâche, CNP, NP égaux à la sélection calculée sur les 10 politiques de `builds` versionnées ; les 8 dépôts couverts par `taches-plateforme/enforce` |
| B (3) | builder (B7) | chargement en succès ; `etape_pipeline` chargée = variante sans E12 du banc B7 ; PipelineRun rendu = témoin |
| F (2) | fermeture (B8) | chargement en succès ; les deux PipelineRuns rendus = témoins |
| D (3) | deb (B10) | chargement en succès ; les deux PipelineRuns rendus = témoins ; `PIPEGO`, `DIGEST_ATTENDU` et `pipego_rempli` chargés |
| V (6) | variantes | trois chargements en succès ; `s4d3` diffère de la variante B11 d'une ligne (`h06`) ; `s6a` de la variante B12 de deux (`h06`, `R`) ; `porte-go-9` de la variante B14 de trois (`h`, `R`, `T`) |
| E (3) | VSA (B13) | chargement en succès ; plus aucun chemin sous `07d/e9` ; copie du manifeste sous `$T`, et la ligne `printf` du manifeste identique à celle de `rejeu-go-4.sh` |
| G (1) | `entree` jouée | code 0, aucune ligne KO |

Bilan prédit : 25 OK, 0 KO. Durée : moins d'une minute.

R1 est la seule mesure neuve sur le fond. Les triplets de `preparer-deb`, `construire-deb` et `prefetch-deb` sont lus dans le
code, et n'ont jamais été mesurés dans le cluster pour la 07d (additif B6). La sélection est calculée par `selecteurs.jq`, le
même évaluateur que les contrôles d'invariant de la 08c, sur les fichiers de git. `sonde-reseau-j7` (sonde de J7) est exclue.

## Critère

- 25 OK : le script frère produit ce que les bancs ont tenu. Ses chemins sont redirigés sans autre changement, et `entree`
  passe sur l'hôte. Il reste à le brancher dans `rejeu.sh`, puis à écrire les prédictions du rejeu entier.
- R1 en échec : une attente du contrôle réseau est fausse. Elle arrêterait le rejeu à B6. Elle est à corriger dans
  `rejeu-bloc.sh` avant tout lancement.
- B, F, D ou V en échec : l'extraction ou la variante du script diffère de celle du banc. Elle est à corriger avant tout
  lancement.
- G1 en échec : une entrée de l'hôte manque ou diffère. Le rejeu serait refusé avant le démontage.

Non couvert : tout ce qui touche le cluster, Zot ou une VM (PipelineRuns, poussées, variantes jouées, VSA, porte), et la
sélection réelle des politiques dans le cluster.

## Résultat du passage 1 (note de 2026-12-01T12:56:32Z)

Passage lancé à 12:55:58Z sur le dépôt `9f4a78b6`. Journal : [rejeu-go-amont-bloc-banc.log](rejeu-go-amont-bloc-banc.log),
gardé tel quel. Bilan : **23 OK, 2 KO**, code 1. Le dossier du banc est effacé.

- A, R0, R1, B, F, D, V et E : conformes. Les extractions et les variantes du script frère sont celles des bancs B7, B8, B10,
  B11, B12, B14, et ses chemins sont redirigés sans autre changement. R1 tient : la sélection calculée sur les 10 politiques
  versionnées de `builds` donne les 5 triplets attendus, ceux de `preparer-deb`, `construire-deb` et `prefetch-deb` compris.
- **R2, défaut du banc.** Pour rendre lisible le gabarit `verification-policy.yaml`, le banc remplace la ligne `@CLE@` par une
  ligne indentée de 6 espaces. Or le bloc `data: |` en exige 8 : `yq` refuse, et la sélection rend vide pour les 8 dépôts.
  Le motif lui-même n'est pas en cause.
- **G1, défaut du script frère.** Le code est 126 : `rejeu-bloc.sh` n'a pas le bit exécutable (mode 100644). `rejeu.sh`
  l'aurait appelé ainsi par `mise exec --`, et le rejeu se serait arrêté à `entree`, avant le démontage. L'étape n'a donc pas
  tourné, et aucun journal n'existe sous `rejeu-bloc-banc-bloc-1/`.

Corrections : le script passe en 100755 ; le banc indente la ligne de 8 espaces, prend un numéro de passage (`PASSAGE=2`,
journal `-2`) et le TAG `banc-bloc-2`. Le passage 2 garde les 25 prédictions ci-dessus.

## Résultat du passage 2 (note de 2026-12-01T12:56:58Z)

Passage lancé à 12:56:44Z sur le dépôt `b7cf3cbb`. Journal :
[rejeu-go-amont-bloc-banc-2.log](rejeu-go-amont-bloc-banc-2.log). Bilan : **25 OK, 0 KO**, code 0, comme prédit. Le dossier du
banc est effacé.

- R2 : les 8 dépôts du contrôle réseau sont couverts par `taches-plateforme` en `enforce`.
- G1 : l'étape `entree` a tourné sous le TAG `banc-bloc-2` (journal
  [entree.log](../../07d-deb-go126/resultats/rejeu-bloc-banc-bloc-2/entree.log), script `1cb37f0e`). Les outils, le fuseau,
  l'archive Go et la clé des tâches sont conformes. Les 8 fichiers signés ont l'empreinte attendue, et leur signature est
  acceptée par `tkn verify` contre `taches.pub`. Les 9 scripts repris, `poc/packaging` et la liste revue sont égaux à HEAD.

Verdict : **script frère tenu à sec.** Il produit les extractions et les variantes tenues par les bancs, et seuls ses chemins
changent. Le contrôle réseau étendu au deb correspond aux politiques versionnées. Un défaut réel a été trouvé et corrigé : le
bit exécutable (passage 1). Reste avant les prédictions du rejeu entier : le branchement dans `rejeu.sh`.

## Passage 3 : corrections sur avis du conseiller, prédictions (note de 2026-12-01T13:05:19Z)

Le conseiller a relevé des défauts que le banc ne voyait pas, parce qu'il ne joue aucune poussée. Deux sont confirmés par
lecture :
- **B5a aurait échoué sur un Zot neuf.** `republier` contrôle tous les fichiers d'un groupe avant de pousser. Or la pipeline
  `prefetch-deb-sample-app` cite `prefetch-deb@4dac0609`, du même groupe `F_TACHES`. Elle a maintenant son groupe et son
  étape, `pipeline_fermeture`, après `taches`, comme `pipeline_fermeture` de M5b.
- **Le type de l'artefact de packaging était faux.** J'avais écrit `…packaging.v1` sans le lire. `deb-go-4.sh` (l. 50) et
  `s4c.sh` portent `application/vnd.supply-chain.packaging-deb.v1`. Le digest dépend de ce type. La valeur est corrigée, et
  `entree` la compare à `deb-go-4.sh` avant le démontage.

Autres corrections :
- `entree` exige `ACCORD`, et contrôle l'ordre des références des fichiers signés (`ordre_references`) ;
- `pousser_vsa` compare le manifeste reconstruit à celui de git **avant** le push, et non plus après ;
- B4 a sa fonction de chargement (`charger_go`) et sa partie locale (`go_local`).

Le passage 3 garde les 25 mesures des passages 1 et 2, et en ajoute 6 :

| Mesure | Prédiction |
|---|---|
| O1 `ordre_references` sur les groupes corrigés | code 0, aucune référence citée avant d'être produite |
| O2 témoin : groupes de `7fc9db05` | code 1, une référence (`prefetch-deb@4dac0609` citée par la pipeline de fermeture) |
| K1 `publier_une` du script frère | égale à celle de `deb-go-4.sh publier`, aux substitutions `PKGV`, `TYPE`, `TAG4` près |
| L1 `charger_go` puis `go_local` | code 0, 2 lignes OK : deux layouts OCI à `2dfbca42` |
| E3 refus avant le push | une ligne de refus dans le texte extrait de `pousser_vsa` |
| G2 `entree` sans `ACCORD` (TAG `banc-bloc-3-temoin`) | code 1, dernière ligne KO : accord nommé absent |

G1 tourne cette fois avec un `ACCORD` de banc, qui n'est pas un accord du propriétaire. Bilan prédit : **31 OK, 0 KO**.

Toujours non couvert : les poussées dans un Zot. Les commandes de poussée sont celles que les bancs B4, B5 et B9 ont jouées
dans un Zot jetable : `bundle` de `commun.sh`, `pousser` d'`entree-go.sh`, et `oras push` de `deb-go-4.sh`, comparé par K1.
L'ordre des contrôles de `republier` est couvert par O1 et O2.

## Résultat du passage 3 (note de 2026-12-01T13:05:48Z)

Passage lancé à 13:05:21Z sur le dépôt `f918c53f`. Journal : [rejeu-go-amont-bloc-banc-3.log](rejeu-go-amont-bloc-banc-3.log),
gardé tel quel. Bilan : **30 OK, 1 KO**, code 1. Le critère littéral (31 OK) n'est pas atteint.

- **G2, KO de forme du banc.** Le témoin sans `ACCORD` s'est comporté comme prédit. Il sort en code 1, et sa dernière ligne
  est `KO   accord nommé absent (ACCORD='…')` ([journal](../../07d-deb-go126/resultats/rejeu-bloc-banc-bloc-3-temoin/entree.log) :
  38 OK avant ce refus). Le banc tronque cette ligne par `cut -c1-30`, qui compte en octets sous `LC_ALL=C`. Le « é » de
  « nommé » prend deux octets, et la ligne tronquée a donc un caractère de moins que l'attendu, écrit en caractères. Le
  journal n'est pas réécrit, et le banc n'est pas relancé pour ce seul défaut de forme (précédents : B5 et B11).
- O1 et O2 : les groupes corrigés ne citent aucune référence avant qu'elle soit produite. Le témoin sur les groupes de
  `7fc9db05` retrouve exactement le défaut : la pipeline de fermeture cite `prefetch-deb@4dac0609` avant sa poussée.
- K1 : la commande de publication du packaging est celle de `deb-go-4.sh`, aux trois substitutions près.
- L1 : la partie locale de B4 redonne deux layouts OCI à `2dfbca42`.
- E3 : le refus avant le push est en place.
- G1 : `entree` passe avec `ACCORD`, sous le TAG `banc-bloc-3`. La liste revue, le type de l'artefact et l'ordre des
  références sont conformes, et les 8 signatures sont acceptées.

Verdict : **script frère tenu à sec**, sur O, K, L, E3, G1 et les 25 mesures reprises. Le défaut de G2 tient au banc seul.
Restent avant le branchement deux lectures demandées par le conseiller : l'état posé par les étapes retirées (S4a, S4b deb,
S4c, S4d), et la mesure de `RJ` sur l'hôte.
