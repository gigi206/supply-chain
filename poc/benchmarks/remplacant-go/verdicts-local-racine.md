# Entrées `local` hors des sources : verdicts

Mesures du 2026-12-04 (`date -u`). Le cadrage et les prédictions ont été commités avant le code
([cadrage-local-racine.md](cadrage-local-racine.md), `360850f3`, 23:25:02Z). Le code, les tests et le banc sont dans
`95c98c85` (23:27:43Z). Décision du propriétaire : « Entrées local ».

**Règle** (`checkLocal`, appelée par `closure.Read` juste après `checkFile`) :
- **Types visés** : uv, poetry, pipfile, composer, bundler.
- **Entrées visées** : de source `local`, qui portent un chemin.
- **Contrôle** : la forme et le confinement de `checkFile`, avec les mêmes messages.
  - `.` reste admis.
  - Un chemin vide ou absolu est refusé.
  - L'existence n'est pas contrôlée.
- **Exclusions** :
  - l'entrée sans chemin. *Correction du 2026-12-05* : une entrée Pipfile sans chemin est désormais refusée plus tôt, par
    le lecteur ([verdicts-pipfile-formes.md](verdicts-pipfile-formes.md)) ;
  - le marqueur `metapackage` de composer.
- **Factorisation** : la forme et le confinement sont passés dans `plainOrRefuse`, que `checkFile` appelle aussi.

## Mesures

Banc [banc/local_racine.sh](banc/local_racine.sh), de 23:26:47Z à 23:27:21Z, binaire `ab0bdc70`.

- Ce binaire a été construit à partir de l'arbre que `95c98c85` commite ensuite.
- Sortie : [resultats/local-racine-1.txt](resultats/local-racine-1.txt), **136 OK, aucun KO**.
- Référence : le même banc, joué avec le binaire d'avant `690d29fc`. Il donne 32 OK et 32 KO, et ces KO sont exactement
  l'écart à corriger.

| N° | Résultat |
|---|---|
| L1 | Variantes `dedans`, `point` et `absent` des sept cas : code 0 (21 sur 21). `closure.json`, `bom.json` et `bom.spdx.json` sont identiques (`cmp`) à la référence pour toutes les variantes admises, témoins compris (72 comparaisons) |
| L2 | Variantes `hors`, `lien`, `absolu` et `vide` des sept cas : refus, sans `bom.json` (28 sur 28). Le motif est « path outside the sources » pour `hors` et `lien`, et « plain relative form » pour `absolu` et `vide` |
| L3 | Témoins npm, pnpm et yarn 1 : `dedans` admis, avec des sorties identiques à la référence ; `hors` refusé avec le même message qu'avant (« path outside the sources: '../hors' » pour npm, « '../hors/package.json' » pour pnpm et yarn 1) |
| L4 | Façade, bundler : `dedans`, `point` et `absent` donnent le code 0 et un `bom.json` ; `hors`, `lien`, `absolu` et `vide` donnent le code 5, sans `bom.json`, avec le motif attendu. Avant le code, `hors` donnait le code 0. x-uv rend toujours le code 8, dedans comme hors |
| L5 | Test `TestLocalEntriesConfined`, cinq types, douze chemins chacun. **Admis** : `lib`, `./lib`, `.`, `absent`, `lib/../lib`, `..` (depuis `src/p`, c'est la racine). **Refusés** : `../..` ; un lien des sources vers l'extérieur ; un chemin absolu ; le chemin vide ; `~/x` ; `a//b`. Le `metapackage` de composer et une entrée Pipfile sans chemin restent admis. **Témoin** : le contrôle coupé, le test échoue 35 fois (7 refus × 5 types). Les 16 paquets de tests Go passent sans retouche des tests existants. Un premier jet du test attendait un refus pour `..` ; c'est le test qui était faux, et il est corrigé avant le commit |
| L6 | Rejeu final sur `95c98c85`, de 23:27:46Z à 23:51:38Z, binaire `ab0bdc70`, le même que celui du banc ([resultats/rejeu-final-14.log](resultats/rejeu-final-14.log)). **Aucun KO.** Comparé au rejeu 13 (heures, dossiers, empreintes et noms temporaires neutralisés), seules diffèrent : le commit du rejeu ; les deux « source : commit » de `konflux_e2e.sh`, qui changent à chaque rejeu ; une durée de yarn (« Done with warnings in 5s » contre « 3s ») ; les 94 lignes du nouveau banc (64 OK sans référence, 30 lignes Hermeto en information, aucun KO). Les 16 paquets de tests Go passent ; la pièce R reste à 43 sur 43 ; les lecteurs donnent 432 valeurs égales sur 432 ; `chemins_file.sh` donne 8 sur 8 et `file_racine.sh` 32 OK |
| L7 | Hermeto 0.64.0, pour information : x-uv refuse `hors`, `lien` et `absolu` (code 5, « escapes the repository root »), et bundler aussi (code 1, « PATH dependencies should be within the package root »). Tous deux **admettent le chemin vide** (code 0), là où closure le refuse. npm `hors` : code 3 (`PathOutsideRoot`). Les codes avant code sont retrouvés |

## Écarts

- **Avec l'oracle `fermer.py`** : voulu ; il reprend ces entrées sans contrôle. Le banc des lecteurs n'est pas touché, car
  `closure read` appelle les lecteurs directement.
- **Avec Hermeto 0.64.0** :
  - pour uv et bundler, closure refuse désormais ce que Hermeto refuse ;
  - il est plus strict sur le chemin vide, que Hermeto admet ;
  - Hermeto ne lit ni poetry, ni Pipfile, ni composer.
- **Choix de session, validés par le propriétaire** : « Oui » (2026-12-05, relevé à 09:29:38Z), en réponse à « Tu valides
  les deux choix (pas de contrôle d'existence, chemin vide refusé), ou tu veux qu'on vérifie aussi que le dossier existe ? » :
  - pas de contrôle d'existence (un dossier `local` absent reste admis, comme chez Hermeto). Prix : un chemin `local` mal
    écrit n'est pas détecté par closure ;
  - le chemin vide est refusé. Prix : écart voulu avec Hermeto, visible par la façade bundler (code 5 contre code 0).

## Limites

- **Formes écrites à la main** : les verrous de poetry `directory`, de Pipfile `path` et de composer `path` sont écrits à la
  main. Aucun corpus n'en porte, et ces outils ne sont pas installés.
- **cargo** : un `path` de `Cargo.toml` n'est pas lu.
- **Existence** : non contrôlée. npm refuse un paquet sans `package.json` ; pnpm, yarn 1 et les cinq types visés admettent
  un dossier absent.
- **Constat à part, hors de ce chapitre** : le lecteur Pipfile fait d'une entrée `{"file": "https://…"}` un composant interne
  sans URL, sans rien télécharger (code 0). Il reste à porter au propriétaire.
