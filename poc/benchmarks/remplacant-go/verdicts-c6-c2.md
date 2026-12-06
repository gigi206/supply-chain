# Chapitre C6 + C2 : verdicts

Cadrage et prédictions : [cadrage-c6-c2.md](cadrage-c6-c2.md), commités avant le code (`52a23a5d`, 17:00:45Z). Code et
témoins : `ab98b1ca` (17:07:48Z), puis `23149728` (17:08:10Z, test aux champs nommés pour `go vet`). Binaire des bancs
d'après code : `64714372`.

## Ce qui a changé

- **C6, clé `lockfile`** : le natif (`fetch`, `read`) et la façade suivent la clé d'un paquet generic.
  - Le chemin est relatif au dossier du paquet, fait de segments simples, et doit y rester une fois les liens suivis, comme le
    vérifie Hermeto. Ce doit être un fichier régulier.
  - `null` vaut la valeur par défaut. Sont refusés : un chemin absolu, une chaîne vide, un nombre, un dossier.
  - La façade refuse une faute de forme à l'entrée (code 4) et le reste avant tout téléchargement (code 5).
  - Les messages nomment le verrou lu ; ceux du verrou par défaut sont inchangés.
- **C2, annotation du backend** : chaque entrée lue reçoit le backend Hermeto de son paquet, et les fusions gardent l'union.
  - Le SPDX de la façade porte une annotation par backend.
  - Son CycloneDX porte un bloc `annotations` après `bomFormat`, avec l'annotateur closure et l'horodatage de
    `SOURCE_DATE_EPOCH`.
  - Un backend en `x-` prend le préfixe `experimental:`.
  - Une entrée dérivée garde le backend tiré de son PURL.

## Verdicts

| N° | Verdict |
|---|---|
| L1 | **Tenue** ([c6-apres-1](resultats/c6-apres-1.txt), 17:06:04Z-17:06:20Z) : `autre-nom`, `silencieux`, `point`, `sous-dossier`, `chemin-paquet`, `lien-dedans` en code 0 avec le seul `files/b.jar` (`silencieux` n'écrit plus `a.tgz`) ; `defaut` et `nul` en `files/a.tgz` ; `deux-paquets` en code 0 avec `files/a.tgz` et `files/b.jar` |
| L2 | **Tenue** : les dix cas en code 1, sans `closure.json`. Messages : « lockfile outside its package directory » (`remonte`, `hors-racine`, `lien-dehors`, `lien-remonte`), « not in a plain relative form » (`absolu-*`), « missing file: rien.lock.yaml », « lockfile is not a regular file » (`dossier`), « package: lockfile must be a non-empty relative path » (`vide`, `non-chaine`) |
| L3 | **Tenue** : les cas admis en code 0, `deps/generic/b.jar` de 18 871 octets comme Hermeto (`nul` : `a.tgz` de 3 730 octets) ; `remonte`, `hors-racine`, `absolu-*`, `vide`, `non-chaine` en code 4 ; `lien-dehors`, `lien-remonte`, `absent`, `dossier` en code 5 ; `deux-paquets` en code 4 (« given twice with different options ») |
| L4 | **Tenue** ([c2-backends-apres-1](resultats/c2-backends-apres-1.txt), 17:06:20Z-17:06:22Z) : ant-launcher `generic`, `a` `npm`, `b` `pnpm`, is-number plat (`file_name=`) `npm`, is-number `pnpm` |
| L5 | **Tenue** : clé `annotations` en deuxième position ; trois annotations `generic`, `npm`, `pnpm` ; sujets triés, annotateur `{"component": {"type": "application", "name": "closure"}}`, horodatage `2025-12-01T00:00:00Z`. cyclonedx-cli valide ce CycloneDX (relevé hors fichier, avant le rejeu) ; le rejeu 22 le revalide |
| L6 | **Tenue** (rejeu 22, [c2-annotations-rejeu22](resultats/c2-annotations-rejeu22.txt)) : SPDX de la façade `pnpm` sur konflux/pnpm et mandataire/pnpm-spdx, `yarn` sur konflux/yarn, `experimental:x-maven` sur konflux/maven, `generic` sur generic_e2e_maven et sur les maven de `generic_sbom` (maven, classifier, sources), `generic` pour le PURL déclaré de `generic_etendu` ; gomod, npm, rpm et generic inchangés |
| L7 | **Tenue** : aucun CycloneDX de la façade sans bloc `annotations` dans le rejeu (0 ligne « aucune ») ; `file-racine/yarn1-ok` en `yarn-classic` ; mobster code 0, sans erreur ni avertissement, sur sample-app et rpm en CycloneDX (sujets rpm compris) comme en SPDX |
| L8 | **Tenue** ([c2-natif-identique-1](resultats/c2-natif-identique-1.txt), 17:06:44Z-17:06:45Z) : `closure.json`, `bom.json` et `bom.spdx.json` du natif identiques entre `96c7d6fd` et `64714372`, sur la source de `c2_backends.sh` et sur `generic_e2e` |
| L9 | **Tenue** : 16 paquets de tests passent (rejeu 22) ; `-race` passe sur closure, hermeto, sbom, lockfiles et common, relancé sur le code final de `23149728` (17:37:15Z-17:37:19Z). Témoins neutralisés un à un (15 mutations, fichiers restaurés après chacune) : tous échouent, après deux reprises (ci-dessous) |
| L10 | **Tenue**. Rejeu final 22 sur `23149728`, 17:08:37Z-17:33:12Z, binaire `64714372` ([resultats/rejeu-final-22.log](resultats/rejeu-final-22.log)) : aucun KO ; 16 paquets de tests ; pièce R 43/43 ; 432/432 ; lecteurs 251/0/1/0 et 13 980/0/19/15, inchangés ; SPDX 68/68 sans faute (59 + 9 sorties natives admises du banc C6) ; CycloneDX 87/87 valides (69 + 9 natives + 8 de la façade du banc C6 + 1 du banc C2). Différences avec le rejeu 21 (journaux comparés, dossier et heures normalisés) : lignes de commit, de binaire et de commit des sources ; durée de yarn ; nom tiré au hasard du dossier temporaire de Hermeto (npm hors) ; cas `autre-nom` de `generic_sbom` passé en code 0 au natif et à la façade (attendu) ; lignes de l'oracle du banc C13 (instables par construction) ; ligne de Hermeto `fichier-dossier` du banc C14 (instable, constat C14) ; sections C6 et C2 nouvelles et totaux SPDX et CycloneDX |

## Constats

- **is-number reste deux composants à la façade** quand npm et pnpm le donnent : l'entrée de pnpm n'a pas d'adresse (`url`
  nulle), celle de npm a l'adresse du registre. Les clés de fusion diffèrent, et la façade écrit deux composants, chacun avec
  son backend. Hermeto en écrit un seul, avec les deux annotations. L'union est donc jugée par les tests seuls
  (`TestMergeKeepsBackends`, `TestHermetoBackendAnnotations`). Aucun banc ne fait fusionner deux backends.
- **Crates trouvées par pip** : le scénario pip du mandataire porte `cargo,pip` dans le CycloneDX de la façade. Les crates
  dérivées d'archives sources gardent le backend tiré de leur PURL (`cargo`), celui que Hermeto leur donne par son backend
  cargo (lu dans `python/pip/rust.py`, non mesuré sur Hermeto).
- **Ordre des annotations de Hermeto** : triées par texte (mesuré : `generic`, `npm`, `pnpm` dans le CycloneDX ; `npm` puis
  `pnpm` sur le paquet SPDX d'is-number).
- **mobster ne garde aucune annotation** dans sa sortie (essai `c2_mobster.sh`, cadrage) : le bloc ne sert qu'aux lecteurs
  directs du `bom.json`.
- **Le complément** (`closure-supplement.json`) reste cherché dans le dossier du paquet, et non à côté d'un verrou placé
  ailleurs par la clé `lockfile`.

## Limites

- **Côté Hermeto, seuls `npm`, `pnpm`, `generic`, `bundler` et `experimental:x-uv` sont mesurés.** `yarn`, `yarn-classic`,
  `experimental:x-maven` et `cargo` pour les crates trouvées par pip sont lus dans son code. L6 et L7 jugent la sortie de la
  façade, pas une égalité mesurée avec Hermeto pour ces noms.
- **Konflux et la clé `lockfile`** : konflux-build-cli (5cc0980d) ne réécrit que l'entrée rpm et transmet le reste tel quel
  (`prefetch_dependencies/main.go` et `utils.go`, lus). Aucun scénario Konflux du banc ne passe la clé : son trajet par
  Konflux n'est pas mesuré.

## Choix de session (validés)

- Chemin absolu refusé, même dans la source (Hermeto l'accepte, même hors de la source).
- Segments simples seulement (`[A-Za-z0-9._@+-]`), comme les entrées `file` et `local` ; Hermeto prend tout nom de fichier.
- Confinement au dossier du paquet, liens suivis, comme Hermeto.
- Le natif suit la clé, à l'écart de l'oracle qui l'ignore.
- `null` vaut la valeur par défaut, la chaîne vide est refusée (Hermeto plante sur elle).
- Deux paquets generic de même `path` admis au natif, refusés par la façade comme par Hermeto.
- Annotateur CycloneDX closure (un composant) au lieu de l'organisation de Hermeto ; horodatage de `SOURCE_DATE_EPOCH`, sinon
  l'heure de l'exécution.
- Les deux composants is-number de la façade (npm et pnpm) restent deux : écart antérieur, non traité.
- Messages des refus de `artifactsShared` inchangés (« … of artifacts.lock.yaml ») même quand le verrou porte un autre nom.

## Erreurs de ma part pendant le chapitre

- **Commit malgré un échec de `go vet`** : la commande enchaînait `go vet … && go test …` puis, après un `;`, le contrôle des
  secrets et le commit. vet a signalé un littéral sans noms de champs dans mon nouveau test (`sbom_test.go`), et le commit
  `ab98b1ca` est passé quand même. Corrigé dans `23149728`, avant le rejeu. Le rejeu tourne sur ce dernier commit.
- **Branche redondante** : le refus d'un dossier comme verrou était écrit deux fois. La mutation l'a montré (témoin muet), et la
  branche en trop a été retirée avant le commit.
- **Mutation mal écrite** pour l'union des composants (la clé restait dans la table) : refaite, le témoin échoue.
- **Premier `TestReadBackends` faux** : il attendait la fusion des entrées npm et pnpm d'is-number, alors que la mesure
  d'avant code montrait déjà deux composants. Corrigé avant le commit.
- **Chemin de mobster** : la première version de `c2_mobster.sh` visait un environnement absent ; corrigée avant toute mesure.

## Validation du propriétaire

Réponse « Je valide » à « Valides-tu ces choix de session ? » (relevé `date -u` juste après la réponse : 17:39:05Z) : les
choix de session ci-dessus sont validés. C6 + C2 est clos. C8 (`auth`) reste ouvert.
