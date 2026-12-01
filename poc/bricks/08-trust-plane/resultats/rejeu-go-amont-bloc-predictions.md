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
