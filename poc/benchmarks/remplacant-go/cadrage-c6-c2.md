# Chapitre C6 + C2 : cadrage

Ouvert le 2026-12-06 sur « C6 + C2 (Recommandé) », en réponse à « Quel chapitre du remplaçant closure ouvrir maintenant ? »
(relevé `date -u` juste après la réponse : 16:34:01Z). Écrit avant tout code. Constats d'origine : C2 et C6 du
[cadrage generic](cadrage-generic.md) (tableau des constats).

## Volet C6 : la clé `lockfile` d'un paquet generic

### Le constat

L'entrée JSON de Hermeto accepte, pour un paquet `generic`, une clé `lockfile` qui désigne un autre verrou
qu'`artifacts.lock.yaml`. La façade la refuse (code 8, « only the default lockfile »). Le natif ignore la clé et lit toujours
`artifacts.lock.yaml`. L'oracle ne la connaît pas.

Lu dans Hermeto 0.64.0 (`core/package_managers/generic/main.py`, l. 48-70) :
- un chemin **absolu** est pris tel quel ;
- un chemin relatif est pris depuis le dossier du paquet (`path`), confiné à la racine des sources (liens suivis), puis doit
  rester dans le dossier du paquet.

### Mesure avant code

Banc `banc/c6_lockfile.sh`, binaire `96c7d6fd` (celui du rejeu 21, code de `eee9af2e`, inchangé depuis), Hermeto 0.64.0, avec
réseau, 16:53:23Z-16:53:38Z, [resultats/c6-avant-1.txt](resultats/c6-avant-1.txt) ; second passage avec deux cas de plus
(`lien-remonte`, `nul`), 16:59:29Z-16:59:44Z, [resultats/c6-avant-2.txt](resultats/c6-avant-2.txt), les autres lignes
inchangées. « A » donne `a.tgz` (is-number), « B » donne `b.jar` (ant-launcher).

| Cas (`lockfile`) | closure natif | façade | Hermeto 0.64.0 |
|---|---|---|---|
| `defaut` : `artifacts.lock.yaml` (A) | code 0, `files/a.tgz` | code 0 | code 0, `a.tgz` |
| `autre-nom` : `outils.lock.yaml` (B), pas de verrou par défaut | code 1, « missing file: artifacts.lock.yaml » | code 8 | code 0, `b.jar` |
| `silencieux` : `outils.lock.yaml` (B), `artifacts.lock.yaml` (A) présent | **code 0, `files/a.tgz`** (le mauvais verrou, sans rien dire) | code 8 | code 0, `b.jar` |
| `point` : `./outils.lock.yaml` | code 1 | code 8 | code 0, `b.jar` |
| `sous-dossier` : `lock/outils.lock.yaml` | code 1 | code 8 | code 0, `b.jar` |
| `chemin-paquet` : path `sous`, `outils.lock.yaml` | code 1 | code 8 | code 0, `b.jar` |
| `remonte` : path `sous`, `../outils.lock.yaml` (dans la source, hors du paquet) | code 1 | code 8 | code 5, « must be inside the package path » |
| `hors-racine` : `../dehors.lock.yaml` | code 1 | code 8 | code 3, `PathOutsideRoot` |
| `lien-dedans` : lien vers `outils.lock.yaml` | code 1 | code 8 | code 0, `b.jar` |
| `lien-dehors` : lien vers un fichier hors de la source | code 1 | code 8 | code 3, `PathOutsideRoot` |
| `lien-remonte` : path `sous`, lien `sous/lien.lock.yaml` vers `../outils.lock.yaml` (dans la source, hors du paquet) | code 1 | code 8 | code 5, « must be inside the package path » |
| `nul` : `null`, `artifacts.lock.yaml` (A) présent | code 0, `files/a.tgz` | code 8 | code 0, `a.tgz` (valeur par défaut) |
| `absolu-dedans` : chemin absolu dans la source | code 1 | code 8 | code 0, `b.jar` |
| `absolu-dehors` : chemin absolu hors de la source | code 1 | code 8 | **code 0, `b.jar`** (lu hors de la source) |
| `absent` : `rien.lock.yaml` | code 1 | code 8 | code 13, `LockfileNotFound` |
| `dossier` : `lock` | code 1 | code 8 | code 1, `IsADirectoryError` (plantage) |
| `vide` : `""` | code 1 | code 8 | code 1, `IsADirectoryError` (plantage) |
| `non-chaine` : `3` | code 1 | code 8 | code 4, « not a valid path » |
| `deux-paquets` : deux paquets generic de path `.`, `a.lock.yaml` et `b.lock.yaml` | code 1 | code 8 | code 4, « conflict by ('generic', '.') » |

- Le cas `silencieux` est le plus grave : le natif rend le code 0 sur un autre verrou que celui demandé.
- Hermeto refuse deux paquets de même type et de même `path`. La façade le refuse déjà quand leurs options diffèrent (code 4,
  « given twice with different options »).

### Ce qui change

1. **Entrée** : pour un paquet `generic`, `lockfile` est lu par le natif (`ReadPackages`) comme par la façade. Sans la clé,
   rien ne change (`artifacts.lock.yaml`). L'oracle ignore la clé : c'est un **écart voulu** avec l'oracle, au natif.
2. **Forme et confinement**, au natif comme à la façade :
   - le chemin doit être une chaîne relative non vide, aux segments simples (`[A-Za-z0-9._@+-]`, `.` et `..` compris), comme
     les chemins des entrées `file` et `local` ;
   - pris depuis le dossier du paquet, liens suivis, il doit **rester dans le dossier du paquet**, comme chez Hermeto ;
   - ce doit être un fichier régulier.
   Un chemin absolu est refusé, même dans la source : Hermeto l'accepte partout, hors de la source compris. Un chemin vide, un
   dossier, un nombre sont refusés. Hermeto plante sur le vide et le dossier. `null` vaut l'absence de clé, comme chez
   Hermeto ; la chaîne vide ne vaut pas la valeur par défaut.
3. **Lecteurs** : `files` (natif), `GenericNames` (façade) et `artifactsShared` (refus C13 et C14) lisent le verrou désigné.
   Les messages nomment ce verrou (« missing file: outils.lock.yaml »).
4. **Façade** : le refus « only the default lockfile » disparaît. Les fautes de forme (absolu, vide, non-chaîne, segment non
   simple) sont refusées à la lecture de l'entrée (code 4). Un verrou qui sort du paquet par `..`, vu sur le texte du chemin
   sans suivre les liens, est refusé là aussi (code 4). Les autres (absent, dossier, lien qui sort du paquet) sont refusés par
   la lecture du verrou, avant tout téléchargement (code 5). Deux paquets generic de même
   `path` restent refusés (code 4).
5. **Deux paquets generic de même `path`** en natif : admis, chacun avec son verrou. Les refus d'adresse et de chemin partagés
   (C13, C14) portent sur l'ensemble.

## Volet C2 : l'annotation du backend

### Le constat

Hermeto annote chaque composant du nom du backend qui l'a trouvé (`core/models/sbom.py`, l. 240-260). Le texte est
`hermeto:backend:<nom>`, ou `hermeto:backend:experimental:<nom>` pour un backend en `x-`. Un composant trouvé par deux
backends porte les deux annotations, triées par texte (l. 985-1007). Le CycloneDX porte un bloc `annotations` de premier niveau
(sujets : les bom-ref), le SPDX une annotation par paquet.

La façade déduit l'annotation du **type de PURL** (`backendOf`, `internal/sbom/hermeto.go`), en SPDX seulement, et son
CycloneDX n'en porte aucune.

### Mesures avant code

- **Relevé du rejeu 21** (`banc/c2_annotations.sh` sur le dossier du rejeu 21, lecture seule, 16:39:10Z-16:39:11Z),
  [resultats/c2-annotations-rejeu21.txt](resultats/c2-annotations-rejeu21.txt) :
  - Hermeto en CycloneDX : `bundler`, `experimental:x-uv`, `generic`, `npm`, `pnpm` ;
  - façade en SPDX : `pnpm` (konflux/pnpm) donne `npm`, yarn 4 (konflux/yarn) donne `npm`, maven-lockfile (konflux/maven)
    donne `x-maven`, un maven d'`artifacts.lock.yaml` donne `x-maven` (Hermeto : `generic`), un PURL déclaré `pkg:npm` d'un
    verrou `closure-1.0` donne `npm` ;
  - façade en CycloneDX : aucune annotation.
- **Deux backends, un PURL** (`banc/c2_backends.sh` : npm sous `a/`, pnpm sous `b/`, tous deux avec is-number 7.0.0 du
  registre, plus un maven d'`artifacts.lock.yaml`), binaire `96c7d6fd`, 16:53:38Z-16:53:40Z,
  [resultats/c2-backends-avant-1.txt](resultats/c2-backends-avant-1.txt) :
  - Hermeto : un seul composant is-number, annoté `npm` puis `pnpm` ; les racines `a` (`npm`) et `b` (`pnpm`) ; ant-launcher
    `generic`. CycloneDX : trois annotations triées par texte (`generic`, `npm`, `pnpm`), annotateur
    `{"organization": {"name": "red hat"}}`, horodatage de l'exécution, sujets triés ;
  - façade : tout en `npm`, ant-launcher en `x-maven`. Elle écrit **deux** composants is-number (le second avec
    `file_name=is-number-7.0.0.tgz`, nom plat de l'archive npm). Cet écart est antérieur au chapitre et n'est pas traité ici.
- **Préfixe `experimental:` en SPDX** : Hermeto sur la source `file-racine/uv-ok` du rejeu 21 (`{"type": "x-uv"}`, SPDX),
  16:59:54Z-16:59:55Z, [resultats/c2-xuv-spdx-1.txt](resultats/c2-xuv-spdx-1.txt) : `Tool: hermeto:backend |
  hermeto:backend:experimental:x-uv` sur les deux paquets.
- **Racines** : `closure read` sur la source de `c2_backends.sh` donne les racines `a` (npm) et `b` (pnpm) comme entrées
  (`source: local`) de leur paquet : l'origine posée sur les entrées les couvre.
- **Bloc ajouté à la main, mobster** (`banc/c2_mobster.sh` sur les CycloneDX de la façade du rejeu 21, rpm et sample-app,
  16:58:49Z-16:58:51Z, [resultats/c2-mobster-avant-1.txt](resultats/c2-mobster-avant-1.txt)) : un bloc `annotations` avec
  l'annotateur prévu et tous les composants en sujets (222 rpm, 4 sample-app) passe cyclonedx-cli, et mobster 4e1b13c rend le
  code 0, sans erreur ni avertissement. Sa sortie ne garde aucune annotation.
- **Lus, non mesurés** : `yarn-classic` pour yarn 1, `yarn` pour yarn 2+, `experimental:x-maven` pour maven-lockfile
  (Hermeto, `create_backend_annotation` de chaque backend). Les crates trouvées par pip dans une archive source passent par le
  backend cargo de Hermeto (`python/pip/rust.py`, l. 160-174) : annotation `cargo`.
- **Consommateurs** : ni mobster (4e1b13c1) ni konflux-build-cli (5cc0980d) ne lisent `hermeto:backend` (recherche dans leurs
  sources).

### Ce qui change (« SPDX + CycloneDX », réponse du propriétaire, relevé `date -u` juste après : 16:50:38Z)

1. **Origine** : à la lecture (`closure.Read`), chaque entrée reçoit le nom Hermeto du backend de son paquet :
   - `npm`, `pnpm`, `bundler`, `cargo`, `gomod`, `pip`, `rpm`, `generic` ;
   - `yarn-classic` pour un `yarn.lock` v1 et `yarn` pour yarn 2+ ;
   - `x-maven` pour maven-lockfile.
   La fusion des entrées (`common.Merge`) et celle des composants (`sbom.Assemble`) gardent l'union. Une entrée sans origine
   (dérivée : modules Go, crates cachées, rpm, …) garde le nom tiré de son PURL, comme aujourd'hui. Pour les crates trouvées
   par pip, ce nom (`cargo`) est celui que donne Hermeto (lu).
2. **SPDX de la façade** : une annotation par backend du composant, triées par texte. Pour un backend en `x-`, le texte est
   `hermeto:backend:experimental:<nom>`. L'annotateur reste `Tool: closure:backend`.
3. **CycloneDX de la façade** : un bloc `annotations` après `bomFormat`, absent s'il est vide, comme chez Hermeto. Il porte une
   annotation par texte, triées par texte, avec les sujets triés (bom-ref). L'annotateur est
   `{"component": {"type": "application", "name": "closure"}}`, et non l'organisation de Hermeto. L'horodatage est la date du
   SPDX de la façade : celle de `SOURCE_DATE_EPOCH` quand la variable est posée, sinon l'heure de l'exécution, comme chez
   Hermeto. Sans la variable, le CycloneDX de la façade dépend donc de l'heure, comme son SPDX aujourd'hui. Aucun banc ne
   compare deux CycloneDX de la façade sans la variable (`mandataire_commun.sh` la pose).
4. **Natif** : l'origine n'est écrite ni dans `closure.json` ni dans les SBOM natifs : leurs octets ne changent pas.

## Prédictions

| N° | Prédiction | Juge |
|---|---|---|
| L1 | Natif : `autre-nom`, `silencieux`, `point`, `sous-dossier`, `chemin-paquet`, `lien-dedans` en code 0 avec le seul `files/b.jar` (`silencieux` : plus de `a.tgz`) ; `defaut` et `nul` inchangés (`files/a.tgz`) ; `deux-paquets` en code 0 avec `files/a.tgz` et `files/b.jar` | `c6_lockfile.sh` |
| L2 | Natif : `remonte`, `hors-racine`, `lien-dehors`, `lien-remonte`, `absolu-dedans`, `absolu-dehors`, `absent`, `dossier`, `vide`, `non-chaine` en code 1, rien d'écrit, message nommant la clé ou le verrou | `c6_lockfile.sh` |
| L3 | Façade : les cas admis de L1 (sauf `deux-paquets`) en code 0, `deps/generic/b.jar` de 18 871 octets comme Hermeto (`nul` : `a.tgz`) ; `remonte`, `hors-racine`, `absolu-*`, `vide`, `non-chaine` en code 4 ; `lien-dehors`, `lien-remonte`, `absent`, `dossier` en code 5 ; `deux-paquets` en code 4 | `c6_lockfile.sh` |
| L4 | Après code, `c2_backends.sh`, façade SPDX : ant-launcher `generic`, `a` `npm`, `b` `pnpm`, les deux is-number `npm` (plat) et `pnpm` | `c2_backends.sh` |
| L5 | Façade CycloneDX : clé `annotations` en deuxième position, trois annotations `generic`, `npm`, `pnpm` (sujets triés, annotateur closure, horodatage `2025-12-01T00:00:00Z` de `SOURCE_DATE_EPOCH`) ; le CycloneDX passe cyclonedx-cli | `c2_backends.sh`, rejeu |
| L6 | Rejeu 22, SPDX de la façade : konflux/pnpm et mandataire/pnpm-spdx en `pnpm`, konflux/yarn en `yarn`, konflux/maven en `experimental:x-maven`, generic_e2e_maven et les maven de `generic_sbom` en `generic`, le PURL déclaré de `generic_etendu` en `generic` ; gomod, npm, rpm, generic inchangés | rejeu final 22, `c2_annotations.sh` |
| L7 | Rejeu 22, CycloneDX de la façade : un bloc `annotations` partout où il y a des composants ; yarn 1 de `file-racine` en `yarn-classic` ; mobster passe sur `konflux/rpm-cyclonedx` et `konflux/e2e-cyclonedx` (sujets rpm compris) | rejeu final 22 |
| L8 | Octets natifs inchangés : `closure.json`, `bom.json` et `bom.spdx.json` du natif identiques entre `96c7d6fd` et le binaire final sur la source de `c2_backends.sh` et sur `generic_e2e` | comparaison archivée |
| L9 | Tests Go : forme et confinement de `lockfile` (admis, refusés, chacun avec son témoin), lecture natif et façade, origine par backend, union à la fusion des entrées et des composants (seul juge : aucun banc ne fait fusionner deux backends, la façade gardant deux composants is-number), rendu SPDX et CycloneDX | `go test` |
| L10 | Rejeu final 22 sans KO ; ne changent que les lignes C6 et C2 attendues (cas `autre-nom` de `generic_sbom` en code 0 au natif et à la façade, annotations), plus les lignes instables déjà connues ; pièce R 43/43 ; lecteurs inchangés | rejeu final 22 |

## Choix de session, à valider

- Chemin absolu refusé, même dans la source (Hermeto l'accepte, même hors de la source).
- Segments simples seulement (`[A-Za-z0-9._@+-]`), comme les entrées `file` et `local`. Hermeto prend tout nom de fichier.
- Confinement au dossier du paquet (comme Hermeto) et non à la seule racine.
- Le natif suit la clé, à l'écart de l'oracle qui l'ignore.
- Deux paquets generic de même `path` admis au natif, refusés par la façade comme par Hermeto.
- Annotateur CycloneDX `closure` (composant) au lieu de l'organisation de Hermeto, et horodatage reproductible.
- Les deux composants is-number de la façade (npm plat et pnpm) restent deux : écart antérieur, non traité.
- `null` vaut la valeur par défaut (comme Hermeto), la chaîne vide est refusée (Hermeto plante).

## Coût

Un rejeu final (environ 21 Go et 26 min) après effacement du dossier du rejeu 21 et relevé de `df`. `c6_lockfile.sh` et
`c2_backends.sh` sont branchés dans `rejeu_final.sh` (réseau, quelques secondes chacun), ainsi que `c2_annotations.sh` sur le
dossier du rejeu. `c2_mobster.sh` reste un essai ponctuel (hors rejeu) : le rejeu passe déjà mobster sur les CycloneDX de la
façade (`konflux_rpm.sh`, `konflux_e2e.sh`).
