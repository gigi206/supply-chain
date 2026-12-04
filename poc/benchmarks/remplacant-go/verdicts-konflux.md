# closure à la place de la CLI hermeto dans Konflux : verdicts

Mesures du 2026-12-04, de 14:14:40Z à 14:28Z (`date -u`). Cadrage et prédictions commités avant le code :
[cadrage-konflux.md](cadrage-konflux.md) (`4cd9e68c`), choix du propriétaire notés au même fichier (`05c6b15f`). Code :
`internal/hermeto`, `internal/sbom/hermeto.go`, `PrepareExcept` dans `internal/environment` (`5fafd8b1`). Les commandes
par défaut (`fetch`, `env`, `inject`) ne changent pas.

Consommateurs réels, installés par mise sur accord du propriétaire :
- konflux-build-cli `5cc0980d`, compilé par Go 1.26.10 (tâche `outils:konflux-build-cli`), qui lance `hermeto` exactement
  comme la tâche `prefetch-dependencies-oci-ta` 0.10.1 (mêmes variables `KBC_PD_*`, sortie `cachi2/output`, montage
  `/cachi2/output`, fichiers `cachi2.env`, `prefetch.env`, `prefetch-env.json`) ;
- mobster 2.6.0 (`4e1b13c1`, tâche `outils:mobster`), `generate oci-image --from-syft --from-hermeto`, avec syft 1.38.0 (déjà
  dans `mise.toml`) comme dans le pipeline.

L'étape de construction n'est pas `konflux-build-cli image build` (buildah) : elle est imitée. La copie de `cachi2` est
montée sur `/cachi2/output` dans un conteneur sans réseau, `prefetch.env` est sourcé, et pour rpm `repos.d` est monté sur
`/etc/yum.repos.d`.

## Référence : le vrai Hermeto dans le même banc

Hermeto 0.64.0 (tâche `outils:hermeto`, le binaire réel) dans [banc/konflux_e2e.sh](banc/konflux_e2e.sh), sample-app
(gomod + npm) :
- prefetch code 0 ;
- construction hors réseau aux empreintes de référence (`99ddc97c…`, `4edbd0c5…`, `aced5612…`) ;
- mobster code 0, en SPDX et en CycloneDX.

Le banc est donc valide avant de remplacer Hermeto. Écarts de banc relevés en route : Hermeto exige une source en dépôt git
et lit son origine (`git fetch origin`). La source est un dépôt d'un commit, l'origine un dépôt nu local.

## Mesures avec closure appelé hermeto

| Cas | Résultat |
|---|---|
| sample-app, SPDX | prefetch code 0 ; `prefetch-env.json` lisible (11 variables) ; `inject-files` réécrit `web/package-lock.json` ; construction hors réseau aux **mêmes empreintes** que la référence ; mobster code 0, 0 erreur |
| sample-app, CycloneDX | même résultat ; mobster sort 8 composants, 8 entrées de dépendances |
| Chemins | aucun fichier de la sortie ne garde le chemin d'écriture, ni en clair, ni dans un `.gz`, ni encodé (`%2F`). Seule exception : le champ `abspath` de `.build-config.json`, qui dit où `inject-files` écrit, comme chez Hermeto |
| Marque pour mobster | `{"name": "hermeto:found_by", "value": "hermeto"}` présente sur nos 4 paquets dans la sortie de mobster (179 sur 179 chez Hermeto) ; créateurs `Tool: closure` |
| rpm (222 paquets), SPDX et CycloneDX | prefetch code 0, avec `include_summary_in_sbom: true` injecté par konflux-build-cli et accepté (vu en debug) ; `hermeto.repo` **identique** à celui de Hermeto 0.65.1 à la racine près ; dnf installe les 222 paquets hors réseau depuis `repos.d` monté sur `/etc/yum.repos.d`, signatures contrôlées ; content-sets `appstream`, `baseos` ; 222 résumés `hermeto:rpm_summary` ; mobster garde 222 rpm (154 x86_64, 68 noarch) |
| Maven (`maven_e2e`, `x-maven`) | complément lu depuis `closure-supplement.json` dans les sources ; sortie **déplacée** vers le point de montage annoncé ; « Loaded 1008 trusted checksums », BUILD SUCCESS ; témoin (jar embarqué changé après `generate-env`) refusé : « Checksum validation failed » |
| Témoins | 4 sur 4 font échouer le prefetch **sans laisser de `bom.json`** : mandataire posé, type pnpm, clé inconnue, rpm altéré dans le cache | *(04/12, 19:37Z : « mandataire posé » remplacé par « identifiant du mandataire posé », le mandataire étant honoré)*

## Après relecture du conseiller (14:48Z à 14:55Z)

- **x-uv** : la façade l'acceptait, mais `env` n'écrit aucun réglage uv (Hermeto : `UV_OFFLINE`, `UV_FIND_LINKS`,
  `UV_FROZEN`, `uv.lock` réécrit) : le prefetch aurait réussi avec une sortie inutilisable. uv n'est pas installé sur l'hôte,
  donc non mesurable : `x-uv` est désormais refusé par son nom.
- **generic** : l'outil range les artefacts sous `deps/files/`, alors que les Containerfiles lisent `deps/generic/<fichier>`
  par chemin littéral (`generic_e2e` de Hermeto : `cp -r /tmp/hermeto-output/deps/generic/ /deps`). La façade pose
  `deps/generic/<fichier>` en lien dur vers le fichier vérifié. Banc [banc/konflux_generic.sh](banc/konflux_generic.sh) :
  prefetch code 0, et dans un conteneur sans réseau la somme de `deps/generic/is-number-7.0.0.tgz` est celle du verrou.
- **Portée** : par la façade, les types mesurés sont gomod, npm, rpm, x-maven et generic. pip, bundler, cargo et yarn 1 ne
  sont passés que par le `env` propre de l'outil (pièce E). La façade les accepte sans essai par konflux-build-cli :
  « remplace Hermeto » n'est établi que pour les cinq types mesurés.
- **Variables** : la construction reçoit 11 variables pour sample-app, contre 5 chez Hermeto (`GOFLAGS=-mod=readonly`,
  `GOTOOLCHAIN=local`, `npm_config_offline=true`…). Ce sont des contraintes en plus sur le Containerfile de l'utilisateur.
- **mobster** : le chemin de fusion (`--from-syft` + `--from-hermeto`) est mesuré ; l'appariement contextuel
  (`--contextualize`), le seul endroit où la marque `hermeto:found_by` agit, n'est pas lancé.
- **deb** : ce n'est pas un type Hermeto ; la façade le refuse comme entrée invalide. L'ouvrir changerait l'entrée au-delà
  du contrat de Hermeto : décision du propriétaire.

## Défauts trouvés et corrigés en route

- Doublons d'entrée comparés en JSON brut : Hermeto juge `{"type": "gomod"}` et `{"type": "gomod", "path": "."}` égaux.
  Trouvé par le test unitaire ; corrigé en comparant la forme normalisée.
- Sur refus, le `bom.json` propre de l'outil restait dans la sortie. Trouvé par le témoin `rpm-alt` ; les SBOM de l'outil
  sont maintenant renommés avant le contrôle des refus.
- Banc : les noms rpm portent l'espace de noms (`rocky_enterprise_software_foundation/…`) ; `GOROOT` posé par mise
  masquait la chaîne 1.26.10 de konflux-build-cli.

## Prédictions face aux mesures

| N° | Prédit | Mesuré |
|---|---|---|
| K1 | konflux-build-cli va au bout avec notre binaire (sample-app, puis rpm) | conforme |
| K2 | fichiers d'environnement lisibles, construction hors réseau, sortie montée ailleurs | conforme (montage `/cachi2/output` en conteneur ; Maven : sortie déplacée sur l'hôte) |
| K3 | aucun chemin d'origine dans la sortie | conforme, sauf `abspath` de `.build-config.json` (attendu, comme Hermeto) |
| K4 | PURL de gomod : sous-ensemble de celles de Hermeto ; manquent paquets Go et module principal | **partiel** : il manque les 174 paquets Go et de la bibliothèque standard ; le module principal est présent chez les deux mais avec des PURL différentes (Hermeto : `pkg:golang/None/<chemin de l'origine>@v0.0.0-…`, issu de l'origine `file://` du banc ; closure : `pkg:golang/example.com/supply-chain/sample-app`) |
| K5 | rpm : PURL égales, `hermeto.repo` de même forme, dnf installe | conforme |
| K6 | mobster accepte notre `bom.json` en SPDX et en CycloneDX | conforme (code 0, 0 erreur, marques reprises) |
| K7 | pièce R inchangée au rejeu entier | voir le rejeu final ci-dessous |

## Ce qui n'est pas fait ou pas mesuré

- **Mandataire de registres** : tu as choisi « Les honorer ». Ce n'est pas codé : une variable `HERMETO_*__PROXY_URL` ou un
  `proxy_url` fait refuser le prefetch (témoin). Dans Konflux, il est actif par défaut (paramètre
  `enable-package-registry-proxy`, `true` par défaut dans konflux-build-cli, lu). Conforma l'exige : règle « Prefetch task has
  package registry proxy enabled » de `policy/release/prefetch_dependencies/prefetch_dependencies.rego`, `effective_on`
  2026-05-13, lue dans la copie locale de la bibliothèque (`~/.cache/supply-chain-argo-l3/conforma-policy/x`, version non
  relevée). Tant que le mandataire n'est pas codé, la tâche doit tourner sans lui, et Conforma refuse alors la release.

  *Correction du 2026-12-04, 19:37Z* ([cadrage-mandataire.md](cadrage-mandataire.md)) : la règle Conforma ne lit que le
  paramètre de la tâche ; konflux-build-cli ne pose les variables que si la plateforme a aussi
  `allow-package-registry-proxy=true`. La dernière phrase était donc trop large : seule une plateforme qui configure un
  mandataire faisait refuser le prefetch. Le mandataire est désormais honoré pour npm, pnpm, yarn 2+, bundler et gomod
  ([verdicts-mandataire.md](verdicts-mandataire.md)) ; le témoin « mandataire posé » est remplacé par « identifiant du
  mandataire posé ».
- **Pas d'essai en cluster** : ni image de tâche, ni bundle, ni buildah, ni Conforma. La construction est imitée.
- **Version** : contrat lu dans Hermeto 0.64.0 ; la tâche 0.10.1 embarque 0.61.0 ; écarts entre versions non relevés.
- **Types non servis, refusés par nom** : pnpm, yarn 2+, rpm `options.ssl` (abonnement RHSM) et filtres d'architecture,
  gems binaires, NuGet et les autres types sans pièce E.
- **SBOM** : composants Go limités aux modules ; `package.json` de npm non réécrit (Hermeto le fait) ; pas de propriété
  `hermeto:missing_hash:in_file`.
- **`--mode permissive`** traité comme strict.

## Rejeu final (K7)

`rejeu_final.sh` sur `5fafd8b1`, de 14:28:08Z à 14:47:26Z, binaire `18a6075f` ([resultats/rejeu-final-5.log](resultats/rejeu-final-5.log)) :
tests Go 16 paquets ; lecteurs 251 et 13 980 altérés sans écart ; sondes sans écart ; **pièce R 43 sur 43** ; témoins 6 sur 6 et
7 sur 7 ; sample-app aux mêmes empreintes ; deb et rpm inchangés ; arêtes 13 cas ; pièce E (anciens et nouveaux types) tenue ;
SPDX 45 sans faute, CycloneDX 45 valides ; bancs Konflux : sample-app SPDX et CycloneDX, rpm SPDX et CycloneDX, Maven et 4
témoins, tous comme mesuré ci-dessus. K7 conforme.

Rejeu final sur `56153384` (x-uv refusé, `deps/generic`), de 14:51:22Z à 15:10:36Z, binaire `e14e30fc`
([resultats/rejeu-final-6.log](resultats/rejeu-final-6.log)) : mêmes résultats que ci-dessus, plus le banc generic (somme du
verrou retrouvée sous `/cachi2/output/deps/generic/`). Pièce R 43 sur 43 ; tous les bancs tenus.

## pnpm servi par env (2026-12-04, 15:29:16Z à 15:29:55Z)

Accord du propriétaire (« Oui, fais-le »). `env` écrit `pnpm_config_registry=file://<sortie>/deps/npm/` et
`PNPM_CONFIG_TRUST_LOCKFILE=true` dès que la fermeture a des paquets npm ; npm et yarn 1 ignorent ces réglages. La façade
hermeto accepte `pnpm` et refuse par son nom un verrou pnpm qui a des entrées hors registre (`tarball`, `repo`, `directory`),
que pnpm irait chercher lui-même. Mesures (pnpm 12.26.0, `antfu/ni`, aide du banc nommée :
`pnpm_config_manage_package_manager_versions=false`, le projet épinglant pnpm 11.20.0) :
- par konflux-build-cli ([banc/konflux_pnpm.sh](banc/konflux_pnpm.sh)) : prefetch code 0, 2 variables pnpm dans
  `prefetch.env`, sortie déplacée vers le point de montage annoncé (aucun chemin d'écriture dans les fichiers lus à la
  construction), 396 paquets installés hors réseau ; témoin (`typescript-6.0.3.tgz` changé) refusé
  (`ERR_PNPM_TARBALL_INTEGRITY`), aucun fichier altéré installé ;
- par `env` seul : banc `pieces_e_types.sh` (rejeu final ci-dessous) ;
- témoins de la façade : `pnpm` remplacé par `x-uv` (refus par son nom), 4 sur 4.

pnpm passe en état 1. yarn 2+ reste refusé (yarn refuse `file:`), en attendant la décision du propriétaire : garder le
refus, ou exécuter yarn au prefetch comme Hermeto.

Rejeu final sur `4347e7c1`, de 15:30:14Z à 15:50:27Z, binaire `eddbebbe` ([resultats/rejeu-final-7.log](resultats/rejeu-final-7.log)) :
tous les bancs tenus, pièce R 43 sur 43 ; pnpm par `env` seul construit (396 paquets, `typescript@6.0.3` installé) et témoin
refusé ; pnpm par konflux-build-cli comme ci-dessus ; témoins de la façade 4 sur 4.
