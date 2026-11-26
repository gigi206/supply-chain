# Étape 1 : scan hors ligne des deb du banc, prédictions (2026-11-26T16:02:51Z)

Sans accord nouveau : lecture anonyme de la base Grype dans Zot, scan sur l'hôte sous `unshare -rn`, comme `banc-hote.sh`
de la 07c. Script : [scan-hote.sh](../scan-hote.sh). Arbres déjà extraits par `dpkg-deb -x` (comparaison du banc). Un passage.

| N° | Mesure | Prédiction |
|---|---|---|
| S1 | couche de la base `vulndb/grype:2026-11-26` | sha256 égal au digest du manifeste |
| S2 | témoin (`f66bbeb2`, go1.24.4) | entrées sur `stdlib` 1.24.4, dont `GO-2026-6859` ; ordre de grandeur du relevé de la 07c (62 sur 67 en `stdlib` le 24/11), compte non tranché avec la base du jour |
| S3 | go-1 (`c665ebea`, go1.26.11) | **0 entrée `stdlib`**, `GO-2026-6859` absente ; entrées sur `github.com/go-chi/chi/v5` seulement (les 5 de l'image `f5e6bcb0`, compte non tranché avec la base du jour) |

Critère : S3 tenue → la phrase « le deb Go amont n'a plus d'entrée stdlib » est mesurée sur le deb du banc (pas sur le deb
final, ni par le CronJob de la plateforme). S3 non tenue → relevé des entrées, carte revue.

## Résultat (note de 2026-11-26T16:05:08Z)

Passage unique : [journal](scan-hote.log), 16:02:53Z, dépôt `9ee775e2`, **6 cas, 0 écart** ; base du 26/11 (construite à
06:22:34Z, couche `2e9c096b…` vérifiée), Grype 0.104.1 ; base effacée à la fin.

| N° | Mesuré |
|---|---|
| S1 | tenu |
| S2 | tenu : témoin, 150 entrées, dont **145 sur `stdlib@go1.24.4`** (`GO-2026-6859` comprise) et 5 sur chi v5.2.3 |
| S3 | **tenu** : go-1, **0 entrée `stdlib`**, `GO-2026-6859` absente ; 5 entrées, toutes sur `github.com/go-chi/chi/v5@v5.2.3` |

Le compte du témoin (145 en `stdlib`) n'est pas comparable aux « 62 sur 67 » relevés par la 07c : ceux-là venaient du scan
de la plateforme (SBOM de Syft, autre forme et autre base), pas de `grype dir:`. Les 5 entrées sur chi du deb Go amont
appellent un VEX pour le deb (celui de l'image, `b139ef42`, porte sur l'image `f5e6bcb0`) : étape 7 de la carte.

Portée : deb du banc, scanné sur l'hôte ; ni le deb final ni le CronJob de la plateforme.
