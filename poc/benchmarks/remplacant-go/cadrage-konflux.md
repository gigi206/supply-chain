# closure à la place de la CLI hermeto dans Konflux : cadrage et prédictions

Écrit le 2026-12-04 à 14:04:34Z (`date -u`), avant tout code. Demande du propriétaire : « il faudra que notre binaire puisse
remplacer la cli hermeto dans le pipeline tekton de konflux, c'est ça l'idée et que le sbom puisse être repris par mobster ».

## Contrat lu (sources, lecture seule)

Versions : tâche `prefetch-dependencies-oci-ta` 0.10.1 (container-build-catalog `69fd7f7`, bundle épinglé par build-definitions
`4ec1a0d9`), image `quay.io/konflux-ci/hermeto:0.61.0` ; konflux-build-cli `5cc0980d` ; mobster `4e1b13c` ; source de Hermeto
lue : 0.64.0 (`1f37e32d`) ; image locale : Hermeto 0.65.1. Les écarts entre 0.61.0, 0.64.0 et 0.65.1 ne sont pas relevés.

**Ce qui appelle `hermeto`.** L'étape `prefetch-dependencies` lance `konflux-build-cli prefetch-dependencies` avec :
- source `/var/workdir/source` et sortie `/var/workdir/cachi2/output` ;
- point de montage `/cachi2/output` ;
- fichiers d'environnement `cachi2.env`, `prefetch.env` et `prefetch-env.json`.

konflux-build-cli lance alors, dans cet ordre :

```
hermeto --version
hermeto --log-level L --mode M [--config-file /mnt/config/config.yaml] fetch-deps <ENTRÉE> --sbom-output-type spdx|cyclonedx --source S --output O
hermeto --log-level L generate-env O --for-output-dir /cachi2/output --output <fichier>    (une fois par fichier)
hermeto --log-level L inject-files O --for-output-dir /cachi2/output
```

- Pour rpm, konflux-build-cli ajoute `include_summary_in_sbom: true` à l'entrée, et `options.ssl` s'il y a un abonnement RHSM.
- Le mandataire de registres arrive par `HERMETO_<TYPE>__PROXY_URL`. Il est activé par défaut, et Conforma l'exige.
- La tâche pose aussi `NETRC` et `REQUESTS_CA_BUNDLE`.

**Ce qui relit la sortie.** L'étape de construction lit, après copie :
- `output/`, monté sur `/tmp/.prefetch-output` et `/cachi2/output` ;
- `prefetch.env`, ou `prefetch-env.json` (liste de `{name, value}`) avec buildah ≥ 1.44 ;
- `output/deps/rpm/<arch>/repos.d`, fusionné dans `/etc/yum.repos.d` ;
- `output/bom.json`, dont elle ne tire que le qualificatif `repository_id` des PURL (`content-sets.json`).

Ensuite, `mobster --from-hermeto output/bom.json` fusionne ce SBOM à celui de syft.

**Ce que mobster exige** (rapport de lecture, citations dans la transcription de la session) :
- SPDX ou CycloneDX 1.4 à 1.6, du même format que syft ;
- en SPDX :
  - la clé `relationships` toujours présente ;
  - une seule référence `purl` par paquet ;
  - la racine sans nom (`SPDXRef-DocumentRoot-File-`, `name: ""`), sinon elle reste comme paquet parasite ;
  - la marque `{"name": "hermeto:found_by", "value": "hermeto"}` octet pour octet, avec les espaces de Python : elle change
    l'appariement contextuel ;
- en CycloneDX : `bomFormat`, `specVersion` et `name` présents, et aucune `purl` nulle. Le filtre par architecture retire des
  composants rpm sans élaguer `dependencies` : une arête vers un composant retiré fait échouer la sérialisation.
- La fusion ne garde des qualificatifs de PURL que `arch`, `os`, `classifier`, `type` et `epoch` : nos PURL doivent coïncider
  avec celles de syft sur le nom, l'espace de noms et la version.

## Conception

`closure` reconnaît son nom d'appel. Lancé comme `hermeto`, il accepte la même ligne de commande. Les commandes par défaut
(`fetch`, `env`, `inject`) ne changent pas : la pièce R en dépend.

1. **`fetch-deps`** :
   - lit l'entrée comme Hermeto (type nu, objet, liste, `{"packages", "flags"}`) et refuse les clés inconnues ;
   - fait la fermeture vérifiée dans `O` (`O/deps` = notre arborescence ; rpm a déjà celle de Hermeto) ;
   - prépare une fois pour toutes l'environnement (`env`, `inject`) dans `O`, avec les chemins rendus relatifs à
     `${output_dir}`, et l'écrit dans `O/.build-config.json` au format de Hermeto ;
   - écrit `O/bom.json` dans la forme de Hermeto, au format demandé ; nos propres SBOM restent à côté ;
   - un type que l'outil ne sait pas servir (pnpm 12, yarn 2+, composer, conan, Gradle) arrête `fetch-deps` sur un refus
     nommé, jamais un succès inutilisable.
2. **`generate-env`** et **`inject-files`** : portages fidèles de Hermeto, purs et rejouables. Ils prennent `.json`, `.env`
   et `.sh`, citent les valeurs comme `shlex.quote`, substituent `${output_dir}` et écrivent les fichiers modèles. Pour rpm :
   `repodata` aux adresses relatives dans `deps/rpm/<arch>/<repoid>/` et `repos.d/hermeto.repo` (`baseurl`, `gpgcheck = 1`).
3. **Chemins.** Aucun chemin de `O` ne doit rester dans le contenu, compressé ou non. Contrôle : construction avec la sortie
   déplacée et montée à `--for-output-dir`, puis recherche de l'ancien chemin sous toutes ses formes.

## Décisions qui reviennent au propriétaire

- **Complément et réglage.** Hermeto n'a pas d'équivalent de nos `--supplement` et `--settings`. Il faut choisir un canal :
  fichier dans les sources, `--config-file`, ou variable d'environnement.
- **Mandataire `HERMETO_*__PROXY_URL`.** Il est actif par défaut et exigé par Conforma, mais il sort de la liste d'hôtes revue.
- **Identité dans le SBOM.** La marque `hermeto:found_by` est fonctionnelle. Le nom d'outil (`Tool: hermeto` ou
  `Tool: closure`) n'est lu par personne.
- **Registre HTTP pour pnpm 12 et yarn 4** (pièce E).
- **Installations pour l'acceptation réelle** : mobster et konflux-build-cli. Avant elles, « repris par mobster » est lu,
  pas mesuré.

## Prédictions

| N° | Prédiction |
|---|---|
| K1 | Tranche 1 (sample-app gomod + npm, puis rpm) : konflux-build-cli, notre binaire appelé `hermeto`, va au bout des quatre commandes, code 0 |
| K2 | Les fichiers d'environnement (`.env`, `.json`) sont lus par le shell et par un analyseur JSON ; sample-app se construit hors réseau, sortie montée ailleurs que là où elle a été écrite |
| K3 | Aucun chemin de la sortie d'origine dans `O` après `inject-files`, compressé ou non |
| K4 | `bom.json` SPDX : les PURL de gomod sont un sous-ensemble de celles de Hermeto 0.65.1 sur la même entrée ; il manque les composants de paquets Go et le module principal (Hermeto les donne, l'outil non) |
| K5 | rpm : PURL égales à celles de Hermeto (déjà mesuré sur 222) ; `hermeto.repo` de même forme ; dnf installe depuis `repos.d` |
| K6 | mobster (si installé) accepte notre `bom.json` sans erreur, en SPDX et en CycloneDX |
| K7 | Pièce R inchangée : rejeu final entier tenu sur le commit final |

## Choix du propriétaire (04/12/2026, entre 14:04:34Z et 14:11:04Z)

- Installations : « oui les 2 mais l'autre dans un venv mise » → tâches `outils:konflux-build-cli` (Go 1.26.10, modules
  contrôlés par sum.golang.org) et `outils:mobster` (venv du Python de mise, dépendances du groupe main installées par
  empreinte depuis le `poetry.lock` de mobster, lancé depuis ses sources) ; lecture confirmée « Oui ».
- Complément et réglage (« que recommande l'advisor ? », puis « Oui, ce partage ») : complément dans un fichier à nom fixe des
  sources, à côté du verrou ; réglage par une section `closure` de `--config-file`, jamais dans les sources. Vérifié avant :
  complément Maven de 82 834 octets (sous les ~128 Kio d'une chaîne d'environnement) ; la section survit à `dropGoProxyFrom`
  de konflux-build-cli ; l'outil refuse déjà un réglage dans les sources, pas un complément.
- Mandataire `HERMETO_*__PROXY_URL` : « Les honorer » (hôte du mandataire ajouté à la liste revue, chaque fichier contrôlé
  contre le verrou).
- Identité : « Tool: closure » dans les créateurs ; seule la marque `hermeto:found_by` imite Hermeto.
