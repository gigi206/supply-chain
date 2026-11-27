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
