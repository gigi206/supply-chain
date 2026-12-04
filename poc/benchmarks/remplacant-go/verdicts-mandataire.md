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

La sortie archivée est celle du premier passage. La ligne X3 gomod y indique « purls communs 0 », parce que la
comparaison ne normalisait pas encore `?type=module`. La sortie du rejeu final fait foi.

## Mesures

| N° | Résultat |
|---|---|
| X1 | Sortie identique avec et sans mandataire, hors marque : arbre `deps/` par empreintes, `closure.json`, `.build-config.json` (dossier du passage neutralisé), `prefetch.env`, `prefetch-env.json`, `bom.json`. Tenu pour gomod (yq, 89 fichiers), npm (setup-node, 474), pnpm (ni, 522), yarn 4 (traefik webui, 1283 dont 622 zips) et bundler (propshaft, 86) |
| X2 | Passage de mesure, hors réseau : **tout** passe par le mandataire, code 0 pour les cinq. Requêtes servies : gomod 89, npm 474, pnpm 522, bundler 86, yarn 1277. Pour yarn, c'est 661 archives et 616 métadonnées npm : les sommes de `yarn.lock` portent sur les zips, et l'empreinte des archives vient des métadonnées, qui passent donc aussi par le mandataire |
| X3 | Marques comparées à Hermeto 0.64.0 sur le même mandataire. **0 marque différente** sur les purls communs, avec la même URL. npm : 474 sur 474. pnpm : 522, en CycloneDX et en SPDX (`sourceInfo`). bundler : 83 ; closure marque en plus 3 variantes de plateforme de nokogiri que Hermeto ne liste pas. gomod : 33 modules ; closure marque en plus 8 modules de test non listés par Hermeto. Hermeto marque en plus 106 paquets Go, que closure ne liste pas (écart connu : modules seuls). yarn n'est pas comparé à Hermeto |
| X4 | Les sept URL sans celle de gomod, demande gomod : aucune variable passée, sortie identique à la base. Les sept URL, demande generic (`generic_e2e` de Hermeto) : sortie identique à la base (ajouté après relecture). rpm et maven ne sont couverts que par le test unitaire `TestProxyPlan` (rpm) ou par rien (maven) |
| X5 | Témoins, tous refusés **sans `bom.json`** : archive altérée par le mandataire (code 5, « sha512 digest mismatch ») ; redirection hors préfixe (code 5, « redirect outside the reviewed list ») ; `HERMETO_PNPM__PROXY_LOGIN` ; identifiants dans l'URL ; `http://` ; liste gomod `…,direct` ; pip et cargo avec leur mandataire (tous code 8). Ajoutés après relecture : URL du mandataire écrite dans un `resolved` de `package-lock.json` (code 5, « URL outside the reviewed list ») ; **pas de repli** : le mandataire répond 404 pour une archive, réseau ouvert, refus (code 5) au lieu d'un téléchargement direct |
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
- **Outil, après relecture du conseiller (19:59Z à 20:09Z)** :
  - **la liste revue s'ouvrait trop** : `Check` admettait le préfixe du mandataire pour toute URL. Une URL donnée par les
    sources sous ce préfixe passait donc, et aurait été enregistrée telle quelle. Témoin unitaire
    `TestProxyPrefixNotAcceptedFromSources`, qui échouait avant la correction. Le préfixe n'est désormais admis que comme
    cible d'une URL de registre réécrite, et le témoin de banc `url-sources` le confirme ;
  - **variable d'un gestionnaire inconnu** (`HERMETO_NOPE__PROXY_URL`) : closure la refusait, Hermeto 0.64.0 l'ignore
    (mesuré). Elle est désormais ignorée et journalisée, sinon une huitième variable posée par konflux-build-cli aurait
    fait refuser toutes les constructions. `HERMETO_HTTP__PROXY_URL` reste refusée, comme chez Hermeto ;
  - **forme de la marque** mesurée avec le `HttpUrl` de Hermeto : hôte en minuscules, `:443` retiré, `/` ajouté à un chemin
    vide, chemin gardé sans `/` final. C'est conforme à `NormalizeProxy`, sauf `%2F` dans le chemin, que Hermeto garde et
    que closure refuse.
- **Outil, avant relecture** : aucun défaut relevé par le banc. Les refus attendus sont tenus par les tests unitaires (`TestProxyFor`,
  `TestProxyPlan`, `TestProxyPrefixOnly`, `TestProxyRedirectStaysUnderPrefix`) : hôtes partagés en désaccord, yarn 1 avec
  npm mandaté, chemins `..` ou `%2f`, redirection hors préfixe.

*Après la phase 2 ([verdicts-mandataire-2.md](verdicts-mandataire-2.md)).*
- Les limites « aucun vrai Nexus », « `/<nom>/<version>` non mesuré » et « pip et cargo non servis » sont levées : les sept
  types passent par un vrai Nexus 3.94.0, yarn compris.
- [resultats/mandataire-1.txt](resultats/mandataire-1.txt) vient de l'ancien banc, avec un mandataire imité.

## Constat hors périmètre (antérieur au mandataire)

Un `package-lock.json` déjà réécrit par `inject-files` (`"resolved": "file:///cachi2/output/deps/npm/…"`) est accepté par
closure : code 0, 475 composants dans le SBOM, **0 fichier vérifié**. Le lecteur npm range tout `resolved` en `file:` comme
source locale, sans vérifier que le chemin reste dans le projet. Sur le même verrou, Hermeto 0.64.0 refuse (code 3,
`PathOutsideRoot`). Ce n'est pas corrigé ici : c'est hors du périmètre du mandataire. `fermer.py`, l'oracle gelé, a ensuite été lu
sur ce point (non exécuté) : il range ces chemins de même, sans contrôle. *Corrigé depuis, sur décision du propriétaire
(« Oui, corrige-le ») : [verdicts-chemins-file.md](verdicts-chemins-file.md).*

## Limites

- **Mandataire imité** : aucun vrai Nexus ni Artifactory n'est mesuré.
- **yarn 2+ dépend d'un point d'accès que Hermeto n'utilise pas** : `/<nom>/<version>` (métadonnées npm, 616 requêtes),
  qui donne l'empreinte des archives. Hermeto, lui, passe par `npmRegistryServer` et c'est yarn qui interroge le
  mandataire. Ce point n'est pas mesuré sur un vrai Nexus.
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
| X4 | types non demandés sans effet | conforme pour gomod et generic ; rpm par test unitaire ; maven non mesuré |
| X5 | témoins refusés sans `bom.json` | conforme, 10 sur 10 (dont 2 ajoutés après relecture, sur un outil corrigé) |
| X6 | aucune URL du mandataire côté construction | conforme |
| X7 | mobster accepte | conforme |
| X8 | variables seulement avec les deux réglages | conforme |
| X9 | rejeu entier | conforme : rejeu final sur `9ec7797f`, de 20:09:28Z à 20:32:37Z, binaire `318467f3` ([resultats/rejeu-final-10.log](resultats/rejeu-final-10.log)). Comparé au rejeu 9 (heures et dossiers neutralisés), il ne change qu'en trois points attendus : le témoin `proxy` devenu `proxy-identifiant`, les lignes du nouveau banc (X1 à X8 comme ci-dessus, X5 10 sur 10), et les commits des sources de banc recréées à chaque passage. Pièce R et autres bancs inchangés |
