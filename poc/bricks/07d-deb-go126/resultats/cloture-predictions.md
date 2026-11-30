# Brique 07d, préparation de la clôture à sec : prédictions et résultats

Ouvert à 2026-11-30T22:46:19Z (heure lue par `date -u`). Tranche commencée au message « continue » (relu à 22:43:20Z). Rien n'est
clos : la clôture est un choix du propriétaire. Avis du conseiller avant l'écriture : deux éléments du seuil ne sont pas encore
prouvés pour `17cc214b`, « 0 stdlib » (aucune mesure archivée ne le dit en clair) et « scanné par le CronJob » (seuls des Jobs
manuels l'ont scanné).

## Mesure 1 : entrées du scan du deb par paquet (`cloture-stdlib.sh`)

Lecture seule par l'auditeur dans Grafana (Loki, lignes d'`entrees-scan`, cible portée sur `17cc214b` en R8d). Rien écrit. Aucun
accord demandé : même forme que `deb-go-6859.sh` de la 07c et `entrees-scan-4-verif.log` (R8e).

| Cas | Prédiction | Confiance |
|---|---|---|
| C1 | 2 scans du deb datés du 30/11 à partir de 20:00Z : R8a puis R9h (`dc00b45b`) | Moyenne (le scan de R8a n'est vu que si `entrees-scan` l'a lu après R8d ; R8e a compté 5 lignes pour le scan « scanne 1796069452 », soit 2026-11-30T20:10:52Z) |
| C2 | 5 entrées dans le dernier scan (une ligne par entrée et par scan, comme en R8e) | Haute |
| C3 | 0 entrée sur un paquet `stdlib` | Haute (go1.26.11 amont ; base Grype sans entrée pour 1.26.11, relevé de la 07c) |
| C4 | 0 entrée `GO-2026-6859` | Haute |
| C5 | 5 entrées sur `go-chi/chi` (les 5 identifiants du VEX `5639b111`) | Haute |
| C6 | 0 entrée KEV | Haute |

Échec du script (réponse vide, champ `package` absent) : rien n'est réécrit ; le journal est renommé `-1` et la cause consignée.

### Passage -1 (lancé à 2026-11-30T22:46:44Z, journal [`cloture-stdlib-1.log`](cloture-stdlib-1.log)) : 5 OK, 1 KO

C1, C3, C4, C5 et C6 conformes : 3 scans du deb sur 24 h (11:17:24Z, 20:10:52Z, 20:32:55Z), le dernier à **0 entrée stdlib, 0 `GO-2026-6859`, 5 entrées sur `pkg:golang/github.com/go-chi/chi@v5.2.3`, 0 KEV**. **C2 à 6 au lieu de 5** : la seconde requête ne filtrait pas `id`, et une ligne sans aucune des trois étiquettes (`{}`, compte 1) s'y ajoute. Défaut du script, pas de la mesure : sa nature n'est pas mesurée (R8e compte à part un document VEX par scan, piste probable, non vérifiée).

Correction (note de 2026-11-30T22:47:02Z) : filtre `id=~".+"` ajouté à la seconde requête, comme à la première ; prédictions C1 à C6 inchangées ; passage 2 lancé après le commit de la correction.
