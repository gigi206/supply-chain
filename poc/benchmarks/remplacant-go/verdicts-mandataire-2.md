# Mandataire de registres, phase 2 (pip et cargo) : verdicts

Mesures du 2026-12-04, de 21:12:10Z (image tirée) à 21:34:55Z (`date -u`). Cadrage et prédictions commités avant le code
(`71836ef8`, amendés en `3ee8b096`). Code et bancs : `9bdb7271`. Décisions du propriétaire : « Oui, phase 2 » et « Vrai Nexus
(Recommandé) ».

**Banc**, en deux temps :
- **Capture**, avec le vrai Nexus 3.94.0 (`docker.io/sonatype/nexus3@sha256:2f5fe227…`), réseau ouvert
  ([banc/nexus_capture.sh](banc/nexus_capture.sh), sortie [resultats/nexus-capture-1.txt](resultats/nexus-capture-1.txt)).
  - Configuration : EULA acceptée, lecture anonyme, cinq dépôts mandataires sans authentification.
  - Le frontal TLS du banc passe les requêtes avec `X-Forwarded-Proto: https`.
  - Les sept projets passent par konflux-build-cli. Ce que closure demande est capturé : 5054 fichiers, 890 Mo, hors git.
    Le manifeste [banc/nexus-captures.sha256](banc/nexus-captures.sha256) est commité.
  - Hermeto 0.64.0 passe sur le même frontal, sans capture, comme oracle des marques.
- **Rejeu**, sans Nexus : [banc/konflux_mandataire.sh](banc/konflux_mandataire.sh), sortie
  [resultats/mandataire-2.txt](resultats/mandataire-2.txt). Il vérifie d'abord le manifeste, puis sert les captures hors
  réseau (`unshare -rn`).

| N° | Résultat |
|---|---|
| Z1 pip | pip-sigstore `install`, avec les mandataires pip et cargo : code 0 sur le vrai Nexus (233 requêtes) et au rejeu. Même arbre `deps/` que sans mandataire (207 fichiers : 180 crates de ses sdists, 26 fichiers pip, 1 archive git). Dans `closure.json`, seule diffère l'`url` de **26** fichiers pip, vers le mandataire (prédit : 27 ; il y a 26 fichiers pip, et non 27). `bom.json` est identique hors marque, sans URL du mandataire. Au rejeu, pip tourne réseau ouvert, car sa crate git (`cryptography-x509`, github.com) ne passe jamais par le mandataire, comme chez Hermeto. Le client HTTP de closure y sort par un `HTTPS_PROXY` mort, et le témoin le confirme : sans mandataire, dans ces conditions, pip échoue sur `pypi.org` |
| Z2 cargo | cargo-fd : code 0 ; 89 requêtes (`config.json` et 88 crates) ; sortie identique hors marque, `closure.json` compris |
| Z3 | Marques face à Hermeto 0.64.0 sur le même Nexus. **0 différence** sur les purls communs pour npm (474), pnpm (522, CycloneDX et SPDX), bundler (83), gomod (33 modules) et cargo (88). Pour pip, 10 différences : 10 crates **locales** des sdists (`cryptography-cffi`, `cryptography-x509`…, `rfc3161-client`, `tsp-asn1`) que Hermeto marque bien qu'aucun fichier ne vienne du mandataire (code de Hermeto : crate sans `source`). closure ne marque que ce qu'il a tiré du mandataire, et n'écrit aucun fichier pour ces crates (vérifié). Les marques s'écrivent `…/pypi-proxy/simple/` et `…/cargo-proxy/`, comme chez Hermeto |
| Z4 | Phase 1 sur le vrai Nexus : gomod 89, npm 474, pnpm 522, yarn 1277 et bundler 86 requêtes, tous code 0. yarn compris : Nexus sert `/<nom>/<version>`. Au rejeu, X1, X2 et X6 tiennent pour les cinq |
| Z5 | Témoins refusés sans `bom.json` : un lien d'index pip hors du préfixe des fichiers (code 5, « file link … outside ») ; un `dl` de cargo sur une autre origine (code 5, « not on the proxy's origin »). Tests unitaires : `TestProxyPipAndCargo` (URL `pypi.org` hors `/simple/` refusée, liens hors préfixe, `files.pythonhosted.org` ou autre hôte refusés, fichier non donné par l'index refusé, `dl` en http de même origine admis, marqueurs, `{sha256-checksum}` refusé, `dl` sur une autre origine ou un autre chemin refusé) et `TestCachedIndexUnderPipProxy` (index pris au cache sous mandataire pip : lien direct refusé) |
| SPDX pip | Mesuré sur le vrai Nexus après relecture ([resultats/nexus-mesures-2.txt](resultats/nexus-mesures-2.txt)). Sans mandataire, les 26 paquets pip ont un `downloadLocation` sur `files.pythonhosted.org` ; avec mandataire, `NOASSERTION` pour les 26, comme chez Hermeto (27 paquets pip, tous à `NOASSERTION`). C'est le seul écart de `bom.json` hors marque, et il ne touche que le SPDX : en CycloneDX, rien. `sourceInfo` : 206 paquets chez closure, 216 chez Hermeto ; il ne diffère que sur les 10 crates locales |
| `dl` en http | cargo-fd derrière le frontal **sans** `X-Forwarded-Proto` : code 0, 89 requêtes ; le journal porte « WARNING cargo registry proxy: config.json gives dl http://… in http … requests go in https to https://… ». Une première version corrigeait le schéma **en silence**, malgré le cadrage : défaut relevé par le conseiller et corrigé, avec un test qui vérifie la note |
| Z6 | Rejeu final sur `7c46e1bf`, de 21:41:37Z à 22:02:32Z, binaire `18bcf547` ([resultats/rejeu-final-12.log](resultats/rejeu-final-12.log)), Nexus déjà retiré : captures vérifiées (5054 fichiers), puis rejouées. Comparé au rejeu 11, les écarts sont tous attendus : la phase « remplir » et les lignes X3 sont passées à la capture ; les libellés « registry proxy for x (x) » ont changé ; X6 vérifie en plus `bom.json` ; pip, cargo et le témoin d'isolement de pip sont ajoutés ; les témoins `pip` et `cargo` sont remplacés par `pip-index-hors` et `cargo-dl-hors` ; le banc `chemins_file.sh` est nouveau. Aucun « KO », pièce R inchangée (43 sur 43) |

## Mesures préalables (avant le code)

- **Index pip de Nexus** : JSON PEP 691, liens relatifs `../../packages/…`, donc hors de `…/simple/`.
- **`dl` de cargo** : derrière le frontal, `https` avec `X-Forwarded-Proto`, et `http` sans lui, avec le même hôte et le même
  port.
- **Hermeto en pip** : purls sans URL ; `downloadLocation` toujours `NOASSERTION`.

## Choix de session, validés par le propriétaire

**Validation** : « Je valide » (2026-12-04, relevé à 22:05:48Z), en réponse à « Tu valides les choix de session du
mandataire (https seul, dl même origine, préfixe pip) ? ». La question portait sur la liste du message de clôture :
- https seul ;
- `dl` de cargo sur l'origine du mandataire (CDN refusé) ;
- autre origine pip refusée ;
- préfixe des fichiers pip élargi ;
- `{sha256-checksum}` refusé ;
- identifiants et listes gomod refusés.

Détail de chaque choix :

- **Préfixe des fichiers pip** : le chemin du mandataire privé de son `simple/` final. Seuls les liens rendus par l'index y
  sont admis.
- **`dl` de cargo** :
  - la même origine est exigée, et la requête part toujours en https vers elle ;
  - un `dl` en http est journalisé ;
  - un `dl` sur une autre origine (un CDN, par exemple) est refusé, là où Hermeto laisse cargo le suivre.
- **`{sha256-checksum}`** est refusé.
- **pip enregistre l'URL du mandataire** dans `closure.json`. L'invariant de la phase 1 (« les URL enregistrées restent
  celles du registre ») ne vaut plus pour pip.
- **Un index pip qui renvoie vers une autre origine est refusé**, là où Hermeto suit le lien. C'est le pendant du CDN de
  cargo.
- **Un mandataire pip configuré en `https://hôte/simple/`** ouvre toute l'origine aux liens de son index.
- **Les 10 crates locales des sdists pip ne sont pas marquées**, contrairement à Hermeto.

## Limites

- **Un seul mandataire mesuré** : Nexus 3.94.0. Artifactory n'est pas mesuré, et la règle « sans `simple/` final » n'y est
  qu'une lecture.
- **Captures** : le rejeu dépend désormais d'un dossier hors git (890 Mo), vérifié par son manifeste. Il faut le refaire
  si les métadonnées des registres changent.
- **Exigences pip à URL directe** : elles restent directes, comme chez Hermeto (journalisées). Les crates git aussi.
- **Isolement de pip au rejeu** : il repose sur un `HTTPS_PROXY` mort, avec un témoin, et non sur `unshare -rn`.
- **yarn** n'a pas d'oracle Hermeto.
- **Pas d'essai en cluster.**
