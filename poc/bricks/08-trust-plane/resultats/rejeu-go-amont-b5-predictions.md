# Rejeu de zéro « go-amont », B5 : banc de republication, prédictions (2026-12-01T08:24:11Z)

Après « continue » (08:19:29Z), à sec, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte, sans VM, sans
cluster et sans le vrai Zot : un Zot jetable 2.1.22 en http sur `127.0.0.1:5079`, dans
`~/.cache/supply-chain-poc/rejeu-go-amont/b5-banc` (hors de `$W`, hors des caches de la 07d). Aucune clé n'est lue et rien
n'est signé. Script : [rejeu-go-amont-b5-banc.sh](rejeu-go-amont-b5-banc.sh), journal `rejeu-go-amont-b5-banc.log`, jamais
réécrit.

## Pourquoi

B5 republie sans signature, depuis git, les 8 fichiers signés de la fermeture de la 07d. Le rejeu n'en tire rien s'il ne
retrouve pas les digests de la liste revue et des pipelines en service. Pour M5b, RE1 à RE7 ont montré que le digest d'un
bundle de tkn 0.46.2 dépend du fuseau : tkn écrit l'époque 0 en heure locale. Or ni `commun.sh` ni `rejeu.sh` ne fixent
`TZ`. Les bundles de la 07d ont donc pris le fuseau de l'hôte (`/etc/localtime` → `Europe/Paris`, décalage `+01:00` relevé avant
08:23:46Z, horodatage de la commande suivante). Le banc mesure les trois cas : TZ absente, TZ=Europe/Paris explicite, TZ=UTC.

## Périmètre

| Fichier signé | Dépôt | Attendu | Source de l'attendu |
|---|---|---|---|
| `06/builder/prefetch-deb` | `tekton/tasks/prefetch-deb` | `4dac0609…` | `taches.yml`, référence exacte |
| `06/deb/preparer-deb` | `tekton/tasks/preparer-deb` | `588617b8…` | `taches.yml`, référence exacte |
| `07d/builder/construire-builder` | `tekton/tasks/construire-builder` | `ee7e49ac…` | `taches.yml`, référence exacte |
| `07d/builder/preparer-builder` | `tekton/tasks/preparer-builder` | `b4635986…` | `taches.yml`, référence exacte |
| `07d/deb/construire-deb` | `tekton/tasks/construire-deb` | `fc29f221…` | `taches.yml`, référence exacte |
| `07d/builder/builder-sbuild` | `tekton/pipelines/builder-sbuild` | `271dbb2f…` | `pipeline-go-bundle.log`, l. 10 |
| `07d/fermetures/prefetch-deb-sample-app` | `tekton/pipelines/prefetch-deb-sample-app` | `83169ee0…` | `fermeture-go-bundle.log`, l. 5 |
| `07d/deb/sample-app-deb-4` | `tekton/pipelines/sample-app-deb` | `8ca3739a…` | `construction-go-4.sh`, l. 67 |

Les digests complets et les sha256 complets des fichiers sont épinglés dans le script. `construire-builder` et
`construire-deb` ont chacun deux références dans `taches.yml` : celles que D2 retirera (`746c2e11`, `3726ff0b`) ne sont pas
attendues. `07d/deb/sample-app-deb.signee.yaml` (`517161f1`, 1.0.0-3) est hors périmètre.

`271dbb2f` et `83169ee0` ne figurent que dans des journaux de poussée, pas dans une constante de script. Le futur script frère
devra les épingler en citant ces journaux.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (7) | outils et environnement | tkn 0.46.2, crane 0.20.6, zot `v2.1.22-0-g6bbc7e5`, `SOURCE_DATE_EPOCH` absente, `TZ` absente, décalage `+01:00` sans `TZ` et `+00:00` sous UTC |
| B (5) | `bundle` extraite de `commun.sh` | contenue telle quelle, `tkn bundle push` et `crane digest` vers `REG_HOTE`, ni `TZ=` ni `--ctime`, configuration vide |
| C (32) | 8 fichiers × 4 | sha256 épinglé, annotation de signature, attendu présent dans sa source, références par digest égales à la liste épinglée (19 au total) |
| H (24) | TZ absente, 8 × 3 | digest = attendu sous deux tags, date de création `1970-01-01T01:00:00+01:00` |
| P (8) | TZ=Europe/Paris | digest = attendu |
| U (16) | TZ=UTC, 8 × 2 | digest différent de l'attendu, date de création `1970-01-01T00:00:00Z` |

Bilan prédit : 92 OK, 0 KO. Durée des poussées : moins d'une minute. Place : moins de 1 Mio.

## Ordre de B5 dans le rejeu, déduit des références

Si le script frère reprend le contrôle « références présentes dans Zot » de `m5b-republier.sh`, B5 se découpe ainsi :

| Partie | Fichiers | Après |
|---|---|---|
| B5a | tâches `4dac0609`, `588617b8`, `ee7e49ac`, `b4635986` ; pipeline `83169ee0` | B1 (`7378260c`) et la plateforme (`c7bebae2`, `68e0ae70`, `7fa92ad3`) |
| B5b | pipeline `271dbb2f` | B4 (`2dfbca42`), B5a et la plateforme (`d21931f3`) |
| B5c | tâche `fc29f221` | B7 (`627a3614`) |
| B5d | pipeline `8ca3739a` | B3 (`50dc73f7`), B8 (`e47f8719`), B9 (`d4b7f14c`), B5a et B5c |

## Critère

- 92 OK : B5 est tenue à sec. Le script frère porte en tête `export TZ=Europe/Paris` et `unset SOURCE_DATE_EPOCH`, comme
  `m5b-republier.sh`, pour ne plus dépendre du fuseau de l'hôte.
- Un digest différent sous TZ absente ou Europe/Paris : c'est un constat. Le fichier de git n'est pas celui en service, il
  faudrait une nouvelle signature, et c'est une décision du propriétaire. Aucun attendu n'est ajusté après coup.
- Un digest égal sous UTC : le contrôle du fuseau ne discrimine pas pour ce fichier, et cela est consigné.

Non couvert : TLS, authentification et compte `poc-ecriture` du vrai Zot ; admission par Trusted Resources dans Tekton ;
Kyverno.

## Résultat (note de 2026-12-01T08:25:05Z)

Passage unique lancé à 08:24:26Z, dépôt `d8b03e85`, journal [rejeu-go-amont-b5-banc.log](rejeu-go-amont-b5-banc.log) :
91 OK, 1 KO, sortie 1. Le journal n'est pas réécrit et le banc n'est pas relancé.

- Le KO est C3 de `sample-app-deb-4` : le contrôle cherchait `sc-stockage.poc.test:5000/tekton/pipelines/sample-app-deb@sha256:8ca3739a…`
  dans `construction-go-4.sh`, qui écrit `$REG/tekton/…` (l. 67). C'est une erreur du contrôle, pas de la mesure. Relu après
  coup : la référence sans registre figure une fois dans `construction-go-4.sh` (l. 67), et la forme complète dans
  `construction-go-4-bundle_pipeline.log` (l. 8) et `construction-go-4-signer_pipeline.log` (l. 13, BUNDLE PRÉDIT). Le script
  frère épinglera `8ca3739a` en citant ces lignes.
- Mesures porteuses toutes tenues :
  - H : 24 sur 24. Sous `TZ` absente, les 8 digests sont ceux de la liste revue et des pipelines en service, sous deux tags,
    avec la date de création `1970-01-01T01:00:00+01:00`.
  - P : 8 sur 8 sous `TZ=Europe/Paris` explicite.
  - U : 16 sur 16. Sous UTC, les 8 digests diffèrent, avec la date `1970-01-01T00:00:00Z`. Le contrôle du fuseau discrimine
    pour chacun des 8 fichiers.
  - C4 : les 19 références par digest sont égales à la liste épinglée.
- Durée des poussées : 1 s. Place : 524 Kio (prédit : moins de 1 Mio). Le Zot jetable est arrêté et le dossier du banc
  effacé (`find … -delete`).

Verdict : **B5 tenue à sec**, sous réserve de la correction de C3. Le script frère portera `export TZ=Europe/Paris` et
`unset SOURCE_DATE_EPOCH` en tête, et suivra le découpage B5a à B5d ci-dessus.
