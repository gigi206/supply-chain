# Étape C à sec : tâches et pipelines de caddy (prédictions)

Écrites le 2026-12-29T20:55:49Z, avant tout passage. Script : [`caddy-taches.sh`](../caddy-taches.sh). Tout se joue sur l'hôte, sans réseau, sans clé et sans signature.

| Étape | Attendu | Confiance |
|---|---|---|
| `rendre` | Deux tâches et deux pipelines lisibles, mêmes images que les tâches signées en service, recette recopiée à l'identique | haute |
| `sources` | v2.11.9 acceptée sur son commit ; refusées : version d'un autre commit, version sans tag, version avec une option ajoutée, sur deux lignes, vide | haute |
| `memoire` 4096 / 5800 | Tailles de la tâche actuelle : **échec probable**. L'état de BuildKit atteint au moins 3507 Mo et compte dans la même mémoire que le compilateur | moyenne |
| `memoire` 5120 / 7800 | Équivalent d'une limite de 8 Gio : image `df740531` | moyenne |

**Choix de la taille** : la plus petite limite qui construit, avec au moins 500 Mo de marge sur le pic de mémoire et sur le tmpfs. Plafond réel : `sc-build` a 10 240 Mo pour tout le nœud.

**Ce que ce banc ne dit pas** : BuildKit v0.34.1 en root, Kata, virtio-fs, les ressources libres du nœud. Seul le pod d'essai les jugera.

## Banc de mémoire, à partir du passage 3

Écrit le 2026-12-29T20:58:50Z. **La mesure du passage 2 ne vaut rien** : runc plaçait la compilation hors du groupe plafonné, avec seize processeurs. Je l'ai vu au pic (1466 Mo), plus petit que le tmpfs qu'il devait contenir (3458 Mo), puis en lisant le groupe du processus `go` pendant un passage de contrôle, non archivé. Seul reste valable : le script de la tâche construit `df740531`.

Le plafond porte maintenant sur la tranche entière, et le banc contrôle que `go` y tourne. Attendus inchangés : échec probable à 4096 / 5800, réussite à 5120 / 7800.

**Passage 4**, écrit le 2026-12-29T21:01:31Z. Au passage 3, l'image sort sous le plafond réel, avec les tailles de la tâche actuelle : **ma prédiction d'échec était fausse**. Le pic n'a pas été relevé (défaut du banc : systemd-run réécrivait une variable). Le passage 4 relève en plus la mémoire non récupérable. Attendu : même image, aucun arrêt faute de mémoire.
