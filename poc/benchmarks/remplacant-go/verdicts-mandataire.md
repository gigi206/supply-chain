# Mandataire de registres (`HERMETO_*__PROXY_URL`) : verdicts

Mesures du 2026-12-04, de 19:49:20Z à 19:57:49Z (`date -u`), binaire `28414dc0`. Cadrage, prédictions et additif à l'ADR 0009
commités avant le code (`a9fbd9e0`). Décisions du propriétaire : « Les honorer », puis « Oui, le mandataire ».

Banc : [banc/konflux_mandataire.sh](banc/konflux_mandataire.sh), sortie archivée dans
[resultats/mandataire-1.txt](resultats/mandataire-1.txt).
- Le prefetch est conduit par konflux-build-cli, avec la configuration de plateforme en INI (`PLATFORM_CONFIG_FILE`, section
  `artifact-registry`, les sept URL).
- Le mandataire de banc ([banc/mandataire_banc.py](banc/mandataire_banc.py)) suit la disposition Nexus du banc de Hermeto
  (`/repository/<type>-proxy/…`) et sert en TLS, sous une autorité de banc.
- Trois passages par projet :
  - **base** : sans mandataire ;
  - **remplir** : avec le mandataire, qui va chercher à l'amont ;
  - **mesure** : avec le mandataire, sous `unshare -rn`, mandataire en copie seule. Aucun autre hôte n'est joignable, et
    il n'y a pas de `CLOSURE_CACHE`.

## Mesures

| N° | Résultat |
|---|---|
| X1 | Sortie identique avec et sans mandataire, hors marque : arbre `deps/` par empreintes, `closure.json`, `.build-config.json` (dossier du passage neutralisé), `prefetch.env`, `prefetch-env.json`, `bom.json`. Tenu pour gomod (yq, 89 fichiers), npm (setup-node, 474), pnpm (ni, 522), yarn 4 (traefik webui, 1283 dont 622 zips) et bundler (propshaft, 86) |
| X2 | Passage de mesure, hors réseau : **tout** passe par le mandataire, code 0 pour les cinq. Requêtes servies : gomod 89, npm 474, pnpm 522, bundler 86, yarn 1277. Pour yarn, c'est 661 archives et 616 métadonnées npm : les sommes de `yarn.lock` portent sur les zips, et l'empreinte des archives vient des métadonnées, qui passent donc aussi par le mandataire |
| X3 | Marques comparées à Hermeto 0.64.0 sur le même mandataire. **0 marque différente** sur les purls communs, avec la même URL. npm : 474 sur 474. pnpm : 522, en CycloneDX et en SPDX (`sourceInfo`). bundler : 83 ; closure marque en plus 3 variantes de plateforme de nokogiri que Hermeto ne liste pas. gomod : 33 modules ; closure marque en plus 8 modules de test non listés par Hermeto. Hermeto marque en plus 106 paquets Go, que closure ne liste pas (écart connu : modules seuls). yarn n'est pas comparé à Hermeto |
| X4 | Les sept URL sans celle de gomod, demande gomod : aucune variable passée, sortie identique à la base |
| X5 | Témoins, tous refusés **sans `bom.json`** : archive altérée par le mandataire (code 5, « sha512 digest mismatch ») ; redirection hors préfixe (code 5, « redirect outside the reviewed list ») ; `HERMETO_PNPM__PROXY_LOGIN` ; identifiants dans l'URL ; `http://` ; liste gomod `…,direct` ; pip et cargo avec leur mandataire (tous code 8) |
| X6 | Aucune URL du mandataire dans ce que lit la construction (`prefetch.env`, `prefetch-env.json`, `.build-config.json`, `closure.json`, `deps/`) : 0 fichier pour les cinq projets |
| X7 | mobster 2.6.0 accepte les SBOM marqués, sans erreur ni avertissement, et garde les marques : 522 en CycloneDX, 528 occurrences en SPDX |
| X8 | Par konflux-build-cli : plateforme sans `allow-package-registry-proxy`, puis paramètre à `false` : aucune variable passée (« Not using package registry proxy because … »), sortie identique à la base. Avec les deux : variables passées et honorées (X1, X2). Témoin de `konflux_temoins.sh` inversé : « identifiant du mandataire posé » remplace « mandataire posé » |

## Défauts trouvés en route

- **Banc** :
  - `.build-config.json` paraissait différer : c'était le chemin absolu des sources, propre à chaque passage. Il est
    désormais neutralisé dans la comparaison.
  - Le `Gemfile.lock` de kamal n'a pas de sommes : closure le refuse avec ou sans mandataire. Le banc prend propshaft.
  - Hermeto exige un dépôt git avec un `origin`.
  - Hermeto ne transmet à Go que `PATH` et `HOME` ; une cale `go` du banc pose l'autorité de banc.
  - La vérification TLS stricte de Python 3.13 exige des extensions de certificat ([banc/ac_banc.sh](banc/ac_banc.sh)).
  - Les purls Go diffèrent de forme (`?type=module`) : ils sont normalisés dans la comparaison.
- **Outil** : aucun défaut relevé par le banc. Les refus attendus sont tenus par les tests unitaires (`TestProxyFor`,
  `TestProxyPlan`, `TestProxyPrefixOnly`, `TestProxyRedirectStaysUnderPrefix`) : hôtes partagés en désaccord, yarn 1 avec
  npm mandaté, chemins `..` ou `%2f`, redirection hors préfixe.

## Limites

- **Mandataire imité** : aucun vrai Nexus ni Artifactory n'est mesuré. En particulier, les métadonnées npm
  (`/<nom>/<version>`, demandées pour yarn) ne sont pas mesurées sur un vrai Nexus.
- **pip et cargo** : non servis (phase 2). Avec leur mandataire, la demande est refusée, jamais faite en direct.
- **Ce qui est refusé** :
  - les identifiants du mandataire, alors que Konflux n'en transmet pas ;
  - le http, que Hermeto admet ;
  - une liste gomod avec `direct`, et deux types qui partagent un hôte de registre avec des mandataires différents.
- **Confiance** : là où la preuve repose sur le premier usage (métadonnées npm de yarn, complément des paquets
  conditionnels), le mandataire en devient la source.
- **Réécriture par hôte** : elle porte sur l'hôte, pas sur le type. Une archive `generic` dont l'URL est sur
  `registry.npmjs.org` passerait aussi par le mandataire npm si npm est demandé avec lui.
- **Marque et cache** : la marque dit « mandataire configuré pour ce registre », comme chez Hermeto. Un fichier servi par
  `CLOSURE_CACHE` est marqué aussi.
- **Pas d'essai en cluster** : rien n'a été mesuré dans un pod Konflux ni face à Conforma.

## Prédictions

| N° | Prédit | Mesuré |
|---|---|---|
| X1 | sortie identique hors marque | conforme (après neutralisation du dossier du passage dans le banc) |
| X2 | tout par le mandataire hors réseau | conforme ; yarn demande aussi 616 métadonnées |
| X3 | mêmes marques que Hermeto | conforme sur les purls communs (npm, pnpm CycloneDX et SPDX, bundler, gomod) ; yarn non comparé |
| X4 | types non demandés sans effet | conforme |
| X5 | témoins refusés sans `bom.json` | conforme, 8 sur 8 |
| X6 | aucune URL du mandataire côté construction | conforme |
| X7 | mobster accepte | conforme |
| X8 | variables seulement avec les deux réglages | conforme |
| X9 | rejeu entier | voir ci-dessous |
