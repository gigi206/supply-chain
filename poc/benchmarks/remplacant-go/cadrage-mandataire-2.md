# Mandataire de registres, phase 2 (pip et cargo) : cadrage et prédictions

Écrit le 2026-12-04 à partir de 21:15:10Z (`date -u`), avant tout code.

**Décisions du propriétaire** :
- « Oui, phase 2 » ;
- « Vrai Nexus (Recommandé) » : `docker.io/sonatype/nexus3@sha256:2f5fe227…` (3.94.0, amd64), tiré à 21:12:10Z. Ce choix
  comprend l'acceptation de l'EULA, la lecture anonyme et des dépôts sans authentification (cargo compris).

Phase 1 : [cadrage-mandataire.md](cadrage-mandataire.md), [verdicts-mandataire.md](verdicts-mandataire.md).

## Mesuré sur le vrai Nexus (21:12:56Z à 21:15Z)

Configuration par [banc/nexus_banc.py](banc/nexus_banc.py) : dépôts `npm-proxy`, `pypi-proxy`, `go-proxy`,
`rubygems-proxy` et `cargo-proxy` (amont `https://index.crates.io`), en accès direct HTTP sur 127.0.0.1:18081.

- **pip** : `/repository/pypi-proxy/simple/idna/` avec `Accept: application/vnd.pypi.simple.v1+json` (l'en-tête que
  closure envoie déjà) rend du JSON PEP 691 (`api-version` 1.1). Les `hashes.sha256` sont présents. Les `url` sont
  **relatives** (`../../packages/idna/3.10/idna-3.10-py3-none-any.whl`), donc sous `/repository/pypi-proxy/packages/…`,
  **hors** du préfixe configuré `…/simple/`. Le fichier y est servi (200, 70 442 octets).
- **cargo** : `/repository/cargo-proxy/config.json` rend `{"dl": "http://127.0.0.1:18081/repository/cargo-proxy/crates",
  "api": …}`. Il n'y a pas de marqueur, donc la règle de cargo donne `dl/{crate}/{version}/download`. Le schéma et
  l'hôte suivent la requête, et restent à mesurer derrière le frontal TLS. `…/crates/itoa/1.0.11/download` rend 200 ;
  l'empreinte du fichier commence par `49f1f148`.
- **npm** : `/repository/npm-proxy/react-icons/5.5.0` rend 200 `application/json`. C'est le point d'accès dont yarn 2+
  dépend en phase 1.

## Amendement après avis du conseiller (mesures de 21:16Z à 21:20:04Z)

- **`dl` de cargo derrière le frontal TLS** (mode `relais`) :
  - avec `X-Forwarded-Proto: https`, Nexus rend `https://127.0.0.1:18443/repository/cargo-proxy/crates` ;
  - sans l'en-tête, il rend `http://127.0.0.1:18443/…`, même hôte et même port.

  **Règle retenue** (choix de session, à confirmer) : `dl` doit avoir l'hôte et le port du mandataire, et son chemin doit
  rester sous celui du mandataire. La requête part toujours en https vers l'origine du mandataire, et un `dl` en http est
  journalisé, jamais corrigé en silence. Un `dl` sur un autre hôte (un CDN, par exemple) est refusé, là où Hermeto laisse
  cargo le suivre.
- **Hermeto 0.64.0 en pip sur ce Nexus**, mesuré sur pip-sigstore `install`, avec les mandataires pip et cargo, derrière le
  frontal :
  - code 0, 376 requêtes servies ;
  - 27 composants pypi, dont 26 marqués avec `https://127.0.0.1:18443/repository/pypi-proxy/simple/` (l'URL configurée) ;
  - 191 composants cargo, dont 190 marqués avec `https://127.0.0.1:18443/repository/cargo-proxy/` ;
  - purls pip **sans** URL (`pkg:pypi/annotated-types@0.8.0`) ; `downloadLocation` de Hermeto : toujours `NOASSERTION`
    (modèle `sbom.py`).
- **Enregistrement pour pip, corrigé** :
  - `bom.json` ne porte pas l'URL du mandataire : un composant pip dont le fichier vient du mandataire prend
    `downloadLocation` `NOASSERTION` ;
  - seul `closure.json`, la trace propre à l'outil, garde l'URL du fichier sur le mandataire. X6 devient : aucune URL du
    mandataire dans ce que lit la construction (fichiers d'env, `.build-config.json`, `deps/`) ni dans `bom.json`, hors
    marque.
- **Exigence à URL directe** (`nom @ https://files.pythonhosted.org/…`) sous mandataire pip : elle reste directe, comme
  chez Hermeto, qui ne passe par le mandataire que pour l'index. Elle est journalisée.
- **Index pris au cache** (`CLOSURE_CACHE`) : un index en cache rend des URL `files.pythonhosted.org`. Sous mandataire
  pip, ces URL sont refusées, jamais téléchargées en direct.
- **`config.json`** est lu à la première crate seulement.
- **Captures** :
  - l'oracle Hermeto passe en relais sans enregistrement ;
  - un manifeste des captures (chemin, sha256) est commité et vérifié par le rejeu ;
  - `rejeu_final.sh` dépend désormais d'un dossier hors git ;
  - capture et rejeu utilisent le même port 18443.
- **Cales du banc** : cargo, appelé par Hermeto sans `SSL_CERT_FILE`, passe par une cale qui pose l'autorité du banc.

## Hermeto 0.64.0 (lu)

- **pip** : le mandataire remplace l'index standard seulement (`query_url`). Les URL de fichiers sont celles que rend
  l'index. Les composants sont marqués avec `str(proxy_url)`.
- **cargo** : registre « sparse » `sparse+<proxy_url>` dans `.cargo/config.toml`, `proxy_url` complété d'un `/`
  (`CargoSettings`). Les crates de crates.io sont marquées, pas celles de git.
- **pip et Rust** : les crates des sdists d'une demande pip sont prises par `fetch_cargo_source`, donc par le mandataire
  **cargo**, et marquées avec lui.

## Ce que l'outil fera

- **pip** :
  - **Index** : `https://pypi.org/simple/<reste>` est demandé à `<mandataire pip><reste>`. Toute autre URL de `pypi.org`
    est refusée quand le mandataire pip est posé, jamais faite en direct.
  - **Fichiers** : l'URL rendue par l'index est résolue contre l'URL de l'index réellement demandée. Elle est admise
    seulement sur la même origine et sous le **préfixe des fichiers** : le chemin du mandataire sans son `simple/` final,
    ou le chemin du mandataire lui-même s'il ne finit pas par `simple/`. Cela élargit le « préfixe exact » de la phase 1,
    et l'additif de l'ADR le dit. L'admission vaut pour les seules URL rendues par l'index, pas pour une URL écrite
    dans les sources.
  - **Somme** : celle du verrou reste exigée. L'index ne fait que localiser le fichier.
  - **Enregistrement** : l'URL du fichier enregistrée (`closure.json`, URL du composant, `downloadLocation` SPDX) est celle
    du mandataire. C'est un écart prédit avec la sortie sans mandataire, et le seul.
- **cargo** :
  - **Correspondance** : `https://static.crates.io/crates/{n}/{n}-{v}.crate` correspond à `dl` lu une fois dans
    `<mandataire cargo>config.json`. Les marqueurs `{crate}`, `{version}`, `{prefix}` et `{lowerprefix}` sont admis ; sans
    marqueur, l'URL devient `dl/{n}/{v}/download`. `{sha256-checksum}` est refusé.
  - **Contrôle de `dl`** : il doit être en https et sous le préfixe du mandataire, sinon refus.
  - **Enregistrement** : les URL enregistrées restent celles de crates.io.
- **pip avec Rust** : les crates des sdists d'une demande pip passent par le mandataire cargo s'il est posé, comme chez
  Hermeto, et sont marquées avec lui.
- **Marques** :
  - pip : URL normalisée de la phase 1 ;
  - cargo : URL normalisée complétée d'un `/`, comme `CargoSettings`.
- **Refus de la phase 1 levés** : pip et cargo avec leur mandataire. Témoins X5 `pip` et `cargo`, et deux cas de
  `TestProxyPlan`, inversés.

## Banc

- **Frontal TLS** : [banc/mandataire_banc.py](banc/mandataire_banc.py) reçoit un mode `relais`. Il passe les requêtes à
  Nexus (`http://127.0.0.1:18081`) avec `Host` et `X-Forwarded-Proto: https`, et garde chaque réponse (corps, code,
  `Content-Type`, `Location`) dans un dossier de captures hors git.
- **Capture** (`banc/nexus_capture.sh`, une fois, réseau ouvert, Nexus démarré) :
  - les sept projets passent par konflux-build-cli derrière le frontal : gomod (yq), npm (setup-node), pnpm (ni),
    yarn 4 (traefik), bundler (propshaft), pip (sigstore, `install`, 207 fichiers dont 180 crates) et cargo (fd, 88) ;
  - Hermeto 0.64.0 passe sur le même frontal, comme oracle des marques ;
  - sortie archivée dans `resultats/`.
- **Rejeu** : `konflux_mandataire.sh` rejoue les captures hors réseau (`unshare -rn`, mode `copie`). Le vrai Nexus
  n'est pas requis par `rejeu_final.sh`.
- **Après** : conteneur et volume supprimés à la fin. Les captures restent hors git, dans `~/.cache`.

## Prédictions (avant code)

| N° | Prédiction |
|---|---|
| Z1 | pip-sigstore par le vrai Nexus : code 0, 207 fichiers d'empreintes égales à la sortie sans mandataire ; `closure.json` ne diffère que par l'`url` des 27 fichiers pip (les 180 crates gardent leur URL crates.io) ; `bom.json` identique hors marque (`downloadLocation` des composants pip à `NOASSERTION` des deux côtés ou seulement sous mandataire : écart relevé et chiffré) |
| Z2 | cargo-fd par le vrai Nexus : code 0, 88 fichiers, sortie identique hors marque, `closure.json` compris |
| Z3 | Marques égales à celles de Hermeto 0.64.0 sur les purls communs, pour pip (crates comprises) et cargo, sur le même Nexus |
| Z4 | Phase 1 rejouée sur le vrai Nexus : X1 et X2 tiennent pour les cinq types, yarn compris (`/<nom>/<version>` servi) |
| Z5 | Témoins (et un `dl` sur une autre origine refusé, un `dl` en http de même origine admis et journalisé) : un fichier rendu par l'index hors du préfixe des fichiers est refusé ; un `dl` en http ou hors préfixe est refusé ; `{sha256-checksum}` est refusé (tests unitaires) ; une URL `pypi.org` hors `/simple/` est refusée |
| Z6 | Le rejeu des captures hors réseau tient comme la capture ; `rejeu_final.sh` entier : pièce R inchangée |
