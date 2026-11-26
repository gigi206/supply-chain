# lintian sur les paquets source et les deb du banc, prédictions (2026-11-26T15:43:23Z)

Suite prévue avant la question de l'axe 1 de la 13a. Hôte seul, hors réseau, racine de la 06 où lintian 2.122.0 est
installé (étape lintian de la 06) ; aucun espace de noms imbriqué. Script : [lintian-go.sh](../lintian-go.sh). Un passage.

| N° | Mesure | Prédiction |
|---|---|---|
| L1 | `.dsc` refaits sur l'hôte | T : `b284bd60…`, G : `b44a39ea…` (préfixes relevés dans les journaux des pods) |
| L2 | source T, `lintian -I` | comme la 06 (révision 1.0.0-2) : 3 tags I (`debian-rules-parses-dpkg-parsechangelog`, `debian-watch-file-is-missing`, `missing-xs-go-import-path-for-golang-package`), pas de `missing-static-built-using-field-for-golang-package` |
| L3 | source G, `lintian -I` | **le tag `missing-static-built-using-field-for-golang-package` reste absent** : `debian/control` garde la ligne `Static-Built-Using: ${misc:Static-Built-Using}`, et la règle (lue par la 06 : `Lintian/Check/Languages/Golang/BuiltUsing.pm`) lit le contrôle source ; lintian ne verrait donc pas que le champ est vide dans le deb. Non tranché : un tag sur `Build-Depends` sans golang |
| L4 | deb témoin et deb go-1, `lintian -I` | non tranché ; aucun tag sur `Static-Built-Using` attendu, la règle étant une règle de source |

Critère : relevé pour la question de l'axe 1 ; aucun verdict ne dépend de lintian seul.

## Résultat (note de 2026-11-26T15:43:53Z)

Passage unique : [journal](lintian-go.log), 15:43:24Z, dépôt `c42ef776` ; copies retirées de la racine de la 06.

| N° | Mesuré |
|---|---|
| L1 | **tenu** : `.dsc` T `b284bd60…` et G `b44a39ea…`, égaux à ceux des pods |
| L2 | **tenu** : source T, les 3 tags I de la 06, pas de tag `Static-Built-Using` |
| L3 | **tenu**, et plus : source G, pas de tag `Static-Built-Using`, **et le tag `missing-xs-go-import-path-for-golang-package` disparaît** : sans `golang-go` dans `Build-Depends`, lintian ne reconnaît plus le paquet comme un paquet Go (déduit de la disparition du tag ; la règle n'est pas relue) |
| L4 | deb témoin : `W: no-manual-page` seul, code 0. **deb go-1 : `E: statically-linked-binary` en plus, code 2** |

Lecture : pour le deb Go amont, lintian lève une **erreur** que le deb de Debian n'a pas. Cause **non relue dans lintian** :
l'erreur apparaît quand le binaire statique n'est plus rattaché à un compilateur Go de Debian (`Static-Built-Using` absent,
`Build-Depends` sans golang) ; le témoin, lui, porte `Static-Built-Using: golang-1.24 (= 1.24.4-1)`. lintian ne voit pas
non plus que `Static-Built-Using` est vide (L3). C'est la donnée de la question sur l'axe 1 de la 13a.

Heures : 15:42:18Z à 15:43:53Z.
