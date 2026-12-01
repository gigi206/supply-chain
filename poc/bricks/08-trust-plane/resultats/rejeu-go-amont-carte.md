# Carte du chantier du rejeu de zéro « go-amont »

Estimation : 13 h, révisée à 22 h le 01/12 (seuil 26 h, inchangé), voir l'[état des lieux](rejeu-go-amont-etat.md). Heures lues par `date -u` dans la commande qui
écrit, ou dans le journal de la session ; l'attente du propriétaire ne compte pas.

| Tranche | Contenu |
|---|---|
| 2026-11-30T23:02:43Z à 23:12:40Z | Choix « Rejeu de zéro, à sec » ; inventaire par un agent de lecture ; essai du relevé du 01/12 côté OK ; relecture de `rejeu.sh`, de la 07d (l. 440-444) et de l'ADR 0003 |
| 2026-11-30T23:12:40Z à 23:16:03Z | État des lieux commité (`20ad2e57`) ; relecture du conseiller ; mesures à sec de la frontière de (b) (`50dc73f7`, `d21931f3`, bloc 05, P2, 20, VSA) ; additif |
| 2026-12-01T07:36:09Z à 2026-12-01T07:36:48Z | Choix « Option (b) » consigné ; relevé des entrées de la chaîne 07d confié à un agent de lecture |
| 2026-12-01T07:36:48Z à 07:49:18Z | Relevé des entrées de la 07d par l'agent ; relecture du conseiller ; fermeture réelle extraite des 8 fichiers signés ; origine de `68e0ae70` et lecture de S4c par S4b relues ; additif correctif et estimation révisée (22 h) |
| 2026-12-01T07:49:18Z à 07:50:47Z | Squelette du protocole du bloc 07d (G1-G2, B1-B14, D1-D4), relectures de `rejeu-entrees.sh` et de S4d3 |
| 2026-12-01T08:03:28Z à 08:09:00Z | « continue » avant 11:15Z : G1 et B3 à sec ; lectures des trois scripts de PipelineRun, de `s4b.sh`, de `vm.sh detruire`, de l'aval de la 06 et de `m5b-rejeu.sh entree` ; empreintes des entrées Go ; relecture du conseiller ; additif du protocole |
| 2026-12-01T08:19:29Z à 2026-12-01T08:25:05Z | « continue » avant 11:15Z : B5 à sec ; relecture de `m5b-republier.sh`, du banc RE1-RE7 et du Zot jetable de `pipeline-go.sh` ; relevé des 8 fichiers signés et de leurs attendus ; relecture du conseiller ; banc et prédictions commités (`d8b03e85`), passage unique (91 OK, 1 KO de contrôle) ; additifs |
| 2026-12-01T08:57:03Z à 2026-12-01T08:59:05Z | « ok on continue ? » : B4 à sec ; relecture de `entree-go.sh`, de ses journaux et de `preparer-builder` ; banc et prédictions commités (`609f7a89`), passage unique (28 OK) ; additifs |
| 2026-12-01T09:16:40Z à 2026-12-01T09:19:47Z | « continue » : B6 à sec, par lecture (s4a/s4d reseau, 08c sortie-builds, pipeline-go reseau, s4d3, 05 m3_reseau, noms des tâches signées) ; relecture du conseiller ; additif |
| 2026-12-01T09:20:29Z à 2026-12-01T09:22:56Z | « continue » : B7 à sec ; relecture de `pipeline-go.sh` (phase pipeline), de ses journaux, de l'essai de l'étape 4 et de `publier-image` ; banc et prédictions commités (`81483ea3`), passage unique (22 OK) ; additifs |
| 2026-12-01T10:19:17Z à 2026-12-01T10:21:07Z | « continue » : B8 à sec ; relecture de `fermeture-go.sh` (phase pipeline), de ses journaux, de son cache et de `publier-fermeture` ; banc et prédictions commités (`96bdcb66`), passage unique (18 OK) ; additifs |
| 2026-12-01T10:28:43Z à 2026-12-01T10:30:27Z | « continue » : B9 à sec ; relecture de `deb-go-4.sh` (pousser, prealables, publier), des lecteurs par tag et des deux dossiers de packaging ; banc et prédictions commités (`74655781`), passage unique (13 OK) ; additifs |
| 2026-12-01T10:36:55Z à 2026-12-01T10:38:28Z | « on est obligé d'attendre pour faire la suite ? » : non ; B10 à sec ; relecture de `construction-go-4.sh` (phase pipeline, constantes), de ses journaux, du rattrapage et de l'essai ; banc et prédictions commités (`a8ab430e`), passage unique (23 OK) ; additifs |
| 2026-12-01T10:53:20Z à 2026-12-01T10:55:37Z | « du coup tu peux continuer ou pas ? » : B11 à sec ; relecture de `s4d3.sh`, de `declencheurs-go-4.sh` et de ses mesures à sec ; banc et prédictions commités (`17b05eb3`), passage unique (12 OK, 1 KO de prédiction sur V1) ; additifs |
| 2026-12-01T10:55:47Z à 2026-12-01T10:57:40Z | B12 à sec dans la suite : relecture de `s6a.sh`, de `scan-go-4.sh` et de ses journaux, d'`entrees-scan.sh` ; banc et prédictions commités (`d01504b2`), passage unique (9 OK) ; additifs |
| 2026-12-01T10:57:49Z à 2026-12-01T10:59:29Z | B13 à sec dans la suite : relecture de `s6b.sh` et de `rejeu-go-4.sh` (pousser_vsa, lire_vsa), des fichiers de VSA archivés ; banc et prédictions commités (`9c39d9e6`), passage unique (9 OK) ; additifs |
| 2026-12-01T10:59:39Z à 2026-12-01T11:00:56Z | B14 à sec dans la suite : relecture de `porte-go-9.sh` et de `politique/porte/vsa.sh` ; banc et prédictions commités (`113606d0`), passage unique (8 OK) ; additifs ; bloc B1 à B14 complet à sec |
| 2026-12-01T11:01:05Z à 2026-12-01T11:01:54Z | D1 relue à sec : lecteurs de `poc/packaging` (git grep), `s4b.sh` l. 82, `06/s1.sh`, `sources.sh`, `lintian.sh`, `13a/paquets.sh` ; additif |
| 2026-12-01T11:48:00Z à 2026-12-01T11:54:02Z | « continue » (après /compact) : D3 (`g7-etat.sh` v3, l. 30 et 32), D4 (additif de `rejeu.sh`), D2 à sec (banc et prédictions commités, `5eeeaa29`, passage unique, 12 OK) ; additifs |
| 2026-12-01T11:54:02Z à 2026-12-01T11:55:23Z | D1 appliquée (`poc/packaging` : `debian/` et `verrou-deb.txt` de la variante, blobs et modes identiques), note datée du README de `poc/packaging` ; additif |
| 2026-12-01T11:55:23Z à 2026-12-01T11:58:16Z | relecture sur avis du conseiller : `s4c.sh` l. 83 et `s4b.sh` l. 82 après D1 ; suite datée de l'additif de `rejeu.sh`, réserve au README de `poc/packaging`, `docs/03`, README de la 07d ; additif |
| 2026-12-01T12:00:08Z à 2026-12-01T12:00:49Z | « Oui, applique D2 » : retrait de `746c2e11` et `3726ff0b` de `taches.yml` (21 références, égal à la variante du banc hors commentaires) ; `docs/03`, README de la 07d ; additif ; bloc D terminé |
| 2026-12-01T12:39:32Z à 2026-12-01T12:45:54Z | « continue » (après /compact) : avis du conseiller (prédictions après le script) ; lectures : 21 références de la liste revue, scan sans VEX (`scan.kev_without_vex`, 0 KEV), blocs 05 et 20, état posé par la 07d hors B1-B14 ; forme du script frère (sourçage, TAG obligatoire) ; additif |
