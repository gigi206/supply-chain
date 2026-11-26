# Étape 6, quatrième partie : porte, prédictions (2026-11-26T21:26:47Z)

Écrites pendant les PipelineRuns `s6-07d-deb-*`, avant tout lancement de [`porte-go.sh`](../porte-go.sh). Si l'artefact publié
n'est pas `734e2abd`, la constante `DEB_GO` est corrigée par un additif avant tout lancement.

Accords nommés : **la pose de la liste revue dans la ConfigMap `porte/porte`** (changement de politique du cluster) ; **les Jobs de
la porte** (pods dans `porte`).

## poser (accord de politique)

- **P0-P1.** La liste du dépôt est sans modification hors commit ; celle du cluster est celle du commit `ef20de14` (07c, étape 4) ;
  depuis, le dépôt a exactement **quatre références de plus** et aucune de moins :
  - `publier-essai@17b50c7c` (07c, étape 7 ; absente du cluster, réserve écrite de la 07c) ;
  - `construire-builder@ee7e49ac` et `preparer-builder@b4635986` (07d, étape 4) ;
  - `construire-deb@fc29f221` (07d, étape 6).
- **P2.** Après le patch de la seule clé `taches.yml` : liste du cluster = dépôt ; les quatre présentes, et `3726ff0b` et
  `746c2e11` toujours là ; autres clés de la ConfigMap inchangées. Retour arrière : la liste de `ef20de14`, reposée de même.

## juger (accord, Jobs de la porte)

- **J0.** Liste du cluster = dépôt ; aucun PipelineRun en cours ; un passage d'horodatage terminé après le lancement.
- **J1.** Deb neuf `734e2abd` : `ec` en succès, sans violation, avertissement `trusted_task.tagged` seul ; horodatage `ok`, toutes
  les enveloppes couvertes ; les cinq règles du PoC parmi les succès (`construction_kata`, `fermeture_plateforme`,
  `image_signature`, `preparation_appariee`, `taches_vues`).
- **J2.** Deb neuf : **VSA refusée et scan refusé** (aucune VSA ni aucun scan de ce digest : étapes 7 et 9) ; le Job est en échec,
  comme pour le deb de la 06 avant S6.
- **J3.** Deb en service `60f25f5c` (non-régression) : le verdict de `s6a-porte.log` du 23/11 : succès, sans violation,
  `trusted_task.tagged`, horodatage `ok`, VSA `ok`, scan `ok`.

**Risque.** `taches_vues` (ou une autre règle) pourrait lire une tâche de la provenance absente de la liste du cluster si `poser`
n'était pas fait : J0 l'empêche. Rien d'autre que `taches.yml` n'est changé ; `porte.rego` est déjà égal au dépôt (relevé du 26/11).

## Additif du 2026-11-26T21:51:20Z : poser

Accord de politique « J'autorise ». P0 à P2 tenues (`porte-go-poser.log`) : liste du cluster = `ef20de14` avant, = dépôt après
(`95a9f5fa…`) ; les quatre références ajoutées, `3726ff0b` et `746c2e11` présentes ; autres clés inchangées (`4af753b9…`). La
réserve de la 07c (« liste du dépôt en avance d'une référence sur le cluster ») est levée. Suite : Jobs de la porte, sur accord.

## Additif du 2026-11-26T21:53:54Z : juger

Accord « J'autorise ». **J0 à J3 tenues, 0 écart** (`porte-go-juger.log`) : passage d'horodatage `horodatage-29928833` ; deb neuf
`734e2abd` : `ec` en succès, sans violation, `trusted_task.tagged` seul, horodatage `ok` (4/4 enveloppes, 4 bundles), les cinq règles
du PoC parmi les succès ; VSA `refus` (0/0, aucune attestation) et scan `refus` (`scan.scan_present`) : Job en échec, comme prédit.
Deb en service `60f25f5c` : succès, horodatage 8/8, VSA `ok` (1/1), scan `ok` (5 énoncés) : verdict du 23/11, à l'énoncé près.
Les Jobs `porte-07d-deb` et `porte-07d-deb06` restent dans `porte`, comme ceux des passages précédents (supprimés au passage suivant).
