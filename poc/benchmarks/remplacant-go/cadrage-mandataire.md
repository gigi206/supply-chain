# Mandataire de registres (`HERMETO_*__PROXY_URL`) : cadrage et prédictions

Écrit le 2026-12-04 à partir de 19:37:37Z (`date -u`), avant tout code. Décisions du propriétaire : « Les honorer »
(cadrage Konflux), puis « Oui, le mandataire » (go du 04/12, après le travail yarn). Avis du conseiller pris avant le code.

## Contrat lu

- **konflux-build-cli 5cc0980d** (`pkg/commands/prefetch_dependencies/main.go`, `pkg/config/hermeto_proxy.go`) : quand le
  paramètre `enable-package-registry-proxy` vaut `true` (défaut) **et** que la configuration de la plateforme porte
  `allow-package-registry-proxy=true`, il pose `HERMETO_<TYPE>__PROXY_URL` pour chaque URL non vide des sept types
  (bundler, cargo, gomod, npm, pip, pnpm, yarn), **quels que soient les types demandés**. La configuration vient de la
  ConfigMap `konflux-info/cluster-config` ou, si `PLATFORM_CONFIG_FILE` est posé, d'un fichier INI (section
  `artifact-registry`). Aucun identifiant n'est transmis.
- **Conforma** (`prefetch_dependencies.rego`, règle `package_registry_proxy_enabled`, `effective_on` 2026-05-13) : ne lit que
  le paramètre de la tâche. Correction de `verdicts-konflux.md` : avec le paramètre à `true` et une plateforme qui
  n'autorise pas le mandataire, konflux-build-cli ne pose aucune variable, et l'outil passait déjà. Le refus ne touchait
  que les plateformes qui configurent un mandataire.
- **Hermeto 0.64.0** (sources installées par `outils:hermeto`, fichiers du mandataire identiques aux sources lues) :
  - réglages : variables `HERMETO_<TYPE>__PROXY_URL`, `__PROXY_LOGIN`, `__PROXY_PASSWORD`, insensibles à la casse,
    prioritaires sur `--config-file` ; une URL avec identifiants intégrés est refusée ; `goproxy_url` hérité devient
    `gomod.proxy_url` ;
  - npm, pnpm, bundler : l'URL de registre est réécrite en « mandataire + chemin » (`patch_url_to_point_to_proxy`) ;
  - yarn 2+ : `npmRegistryServer` = mandataire ; yarn 1 n'utilise aucun mandataire ;
  - gomod : `GOPROXY` = valeur reçue (liste possible) ; marque seulement si la liste contient autre chose que
    `https://proxy.golang.org` et `direct` ;
  - pip : le mandataire sert d'index (API simple), seulement à la place de l'index standard ;
  - cargo : registre « sparse » déclaré dans `.cargo/config.toml` ;
  - SBOM : CycloneDX `externalReferences` `{type: distribution, comment: "proxy URL", url: <mandataire>}` sur les composants
    venus du registre ; SPDX `sourceInfo` (URL jointes par `;`).

## Ce que l'outil fera (phase 1)

- **Réécriture au transport** : un téléchargeur placé sous le cache (`CLOSURE_CACHE`) traduit l'URL canonique
  (`https://registry.npmjs.org/…`, `https://proxy.golang.org/…`, `https://rubygems.org/…`) en « mandataire + chemin ». Les
  URL enregistrées (`closure.json`, purls, SBOM hors marque) restent les URL canoniques.
- **Liste revue** : l'origine exacte du mandataire et son préfixe de chemin sont admis, pas l'hôte entier, et cette admission
  n'est pas écrite dans `closure.json`. C'est plus étroit que la lettre de la décision (« hôte ajouté à la liste revue »). Le
  port peut différer de 443, mais **https seul** : c'est plus strict que Hermeto, qui admet http.
- **Contrôle** : chaque fichier reste contrôlé contre le verrou comme sans mandataire. Il n'y a aucun repli vers le registre
  direct, et une redirection du mandataire hors de son préfixe est refusée.
- **Types couverts** : npm, pnpm, yarn 2+ (closure télécharge, yarn ne voit que la boucle locale), bundler et gomod.
- **gomod** : une seule URL, ou une liste canonique (`https://proxy.golang.org`, `direct`), qui vaut alors « pas de
  mandataire ». Toute autre liste est refusée (code 8).
- **Hôtes partagés** : si deux types demandés partagent un hôte (npm, pnpm et yarn sur `registry.npmjs.org`) avec des
  mandataires différents, ou l'un avec et l'autre sans, la demande est refusée (code 8).
- **Refus explicites (code 8)** :
  - pip ou cargo demandés **avec** leur mandataire : non servis en phase 1, jamais en direct sans le dire ;
  - `__PROXY_LOGIN` ou `__PROXY_PASSWORD` posés ;
  - identifiants dans l'URL, schéma autre que https, requête ou fragment dans l'URL.
  Une variable de mandataire d'un type non demandé est ignorée, comme le fait Hermeto.
- **yarn 1** : pas de mandataire, comme Hermeto. Une ligne de journal le dit.
- **Requêtes sans somme du verrou** : les métadonnées npm (`sources.go:97`) passent aussi par le mandataire. Là où la preuve
  repose sur le premier usage, c'est le mandataire qui en devient la source.
- **Marque du SBOM** : la forme de Hermeto, posée sur les composants dont l'URL a été réécrite.

## Prédictions (avant code)

| N° | Prédiction |
|---|---|
| X1 | Sortie identique avec et sans mandataire (`closure.json`, arbre `deps/`, fichiers d'env, `bom.json` hors marque) pour gomod (yq), npm (setup-node), pnpm (ni), yarn (traefik) et bundler (kamal) |
| X2 | Hors réseau (`unshare -rn`), tous les téléchargements de registre passent par le mandataire de banc : ses requêtes servies égalent les fichiers téléchargés, plus les métadonnées listées |
| X3 | Marque : mêmes composants et mêmes URL que Hermeto 0.64.0 sur le même mandataire de banc (npm, pnpm, bundler ; gomod si Hermeto y tourne hors réseau) |
| X4 | Les sept variables posées, avec une demande rpm, generic, maven ou gomod sans mandataire gomod : résultat inchangé |
| X5 | Témoins, tous refusés sans `bom.json` : archive altérée par le mandataire, redirection hors préfixe, `PROXY_LOGIN`, identifiants dans l'URL, `http://`, liste gomod non canonique, pip ou cargo avec leur mandataire |
| X6 | Aucune URL de mandataire dans `.build-config.json`, les fichiers d'env ni `closure.json` |
| X7 | mobster accepte les SBOM marqués (SPDX et CycloneDX) |
| X8 | Par konflux-build-cli (`PLATFORM_CONFIG_FILE`) : variables passées seulement si `allow-package-registry-proxy=true` et le paramètre à `true` ; le témoin `proxy` de `konflux_temoins.sh` s'inverse |
| X9 | `rejeu_final.sh` entier : pièce R 43 sur 43, autres bancs inchangés |

## Banc prévu

- **Mandataire de banc** (Python, TLS avec une autorité de banc passée par `SSL_CERT_FILE`). Il suit la disposition Nexus du
  banc de Hermeto (`/repository/<type>-proxy/…`), journalise chaque requête, et peut altérer un fichier ou rediriger.
  - Premier passage en réseau : il va chercher à l'amont et garde une copie.
  - Passages suivants sous `unshare -rn` : copie seule, et sans `CLOSURE_CACHE`, sinon le mandataire ne verrait rien.
- Le vrai chemin est conduit par konflux-build-cli avec `PLATFORM_CONFIG_FILE`.
- Oracle de la marque : Hermeto 0.64.0 sur le même mandataire.

Limites connues d'avance :
- le mandataire de banc imite Nexus ; aucun vrai Nexus ni Artifactory n'est mesuré ;
- pip et cargo restent à faire (phase 2), et les identifiants ne sont pas servis.
