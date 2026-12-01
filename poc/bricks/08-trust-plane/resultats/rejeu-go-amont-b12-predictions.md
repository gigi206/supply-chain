# Rejeu de zéro « go-amont », B12 : variante de s6a.sh pour le scan du deb, prédictions (2026-12-01T10:57:05Z)

À sec, dans la suite de B11, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte seul : ni cluster, ni
Zot, ni VM. Le dossier `~/.cache/supply-chain-poc/rejeu-go-amont/b12-banc` est effacé à la fin. Script :
[rejeu-go-amont-b12-banc.sh](rejeu-go-amont-b12-banc.sh). Journal : `rejeu-go-amont-b12-banc.log`, jamais réécrit.

## Pourquoi

Le rejeu actuel pose le scan du deb avec `s6a.sh periodique`, `fraicheur` et `grafana`, puis `entrees-scan.sh pose` de la 07a
(`rejeu.sh`, l. 248-262). `s6a.sh` vise le deb de la 06 par une seule constante, `DEB_REF` (l. 54, `60f25f5c`), dont dérive
`DEB_DIGEST` (l. 233). La 07d a fait basculer les cibles en place avec `scan-go-4.sh`, une étape relative à un état existant
que le rejeu n'aura pas.

La forme proposée est une variante de `s6a.sh` produite par le script frère, avec une seule substitution :
`60f25f5c` → `17cc214b`. `APP_REF` (`f5e6bcb0`) est inchangé, car le rejeu reconstruit cette image en J7 (`rejeu.sh`,
l. 67-69). Le passage du drop-in de fraîcheur entre les états successifs (06, 07c, 07d étape 7, R8) ne remplaçait que les
digests. Le drop-in rendu par la variante devrait donc être, à l'octet près, celui que la 07d a installé en R8.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (2) | entrées | `s6a.sh` égal à HEAD ; `60f25f5c` une seule fois |
| V (3) | variante | diff d'une ligne retirée et d'une ajoutée ; ligne `DEB_REF` ; syntaxe valide, plus aucun `60f25f5c` |
| F (2) | drop-in de fraîcheur | commande `printf` d'`etape_fraicheur` présente telle quelle ; drop-in rendu avec `f5e6bcb0` et `17cc214b` = `6112b4af…`, installé par la 07d (`scan-go-4-fraicheur.log`, l. 12) |
| E (1) | `entrees-scan.sh` | aucun digest de deb écrit en dur |
| H (1) | horaire | `HORAIRE_DEB` = `15 11 * * *` |

Bilan prédit : 9 OK, 0 KO. Durée : une seconde.

## Critère

- 9 OK : la forme de B12 est tenue à sec. B12 = variante de `s6a.sh` (une substitution), avec `periodique` (attente hors de
  09:00-12:59 UTC gardée), `fraicheur` et `grafana`, puis `entrees-scan.sh pose`, après B10.
- F2 différent : le drop-in de la 07d n'est pas celui que la variante poserait. C'est un constat sur l'état en service, à
  consigner ; la forme n'est pas remise en cause.

Non couvert : les étapes elles-mêmes (cluster, Zot, sc-stockage, Grafana), le contenu du scan (base Grype du jour, VEX
`5639b111` à re-signer après le rejeu) et `porte` (B14).

## Résultat (note de 2026-12-01T10:57:40Z)

Passage unique lancé à 10:57:25Z sur le dépôt `d01504b2`. Journal : [rejeu-go-amont-b12-banc.log](rejeu-go-amont-b12-banc.log).
Bilan : 9 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé.

- V : la variante ne change que la ligne `DEB_REF`.
- F : le drop-in rendu avec `f5e6bcb0` et `17cc214b` est identique, à l'octet près (`6112b4af…`), à celui que la 07d a
  installé sur sc-stockage en R8. Le rejeu reposerait donc exactement la configuration en service.
- E et H : `entrees-scan.sh` n'écrit aucun digest de deb en dur, et l'horaire reste 11:15 UTC.

Verdict : **forme de B12 tenue à sec.** B12 = variante de `s6a.sh` (une substitution) avec `periodique`, `fraicheur` et
`grafana`, plus `entrees-scan.sh pose`, dans l'ordre de `rejeu.sh` (l. 248-262), après B10.
