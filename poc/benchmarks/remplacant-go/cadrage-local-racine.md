# Entrées `local` hors des sources : cadrage et prédictions

Écrit le 2026-12-04, avant tout code. Décision du propriétaire : « Entrées local » (relevé à 23:16:27Z), en réponse à une
question qui proposait de mesurer d'abord si un chemin hors des sources passe.

## Ce qui est mesuré avant code

Binaire `690d29fc`, construit depuis `261c5618`. Projets minimaux de [banc/local_racine.py](banc/local_racine.py), chacun avec
une seule entrée `local` et aucune dépendance de registre. Mesures : [resultats/local-racine-avant.txt](resultats/local-racine-avant.txt),
de 23:18:04Z à 23:23:21Z.

- **Déjà refusé par closure** : npm, pnpm et yarn 1 refusent `../hors` (« path outside the sources »). Leurs lecteurs passent
  le chemin à `common.Within`, directement ou par `jsLocal`.
- **Admis par closure (code 0, `bom.json` écrit)**, pour toutes les variantes `hors`, `absolu`, `lien` (lien des sources vers
  l'extérieur), `vide`, `point` et `absent` :
  - uv `editable`, `directory` et `virtual` ;
  - poetry `directory` ;
  - Pipfile `path` ;
  - composer `dist.type = path` ;
  - bundler `PATH` (`remote`).
- **Hermeto 0.64.0** refuse `../hors` :
  - pour x-uv, dans les trois genres (code 5, « escapes the repository root ») ;
  - pour bundler (code 1, « PATH dependencies should be within the package root ») ;
  - pour npm (code 3, `PathOutsideRoot`).

  Il admet un dossier absent (code 0) pour npm, x-uv et bundler. Il ne lit ni poetry, ni Pipfile, ni composer.
- **Par la façade** : bundler `hors` donne **code 0 et un `bom.json`**, là où Hermeto refuse. x-uv rend le code 8 (« not served
  by closure »), dedans comme hors.
- **L'oracle `fermer.py`** reprend ces entrées sans contrôle : `python.py` l. 166 (uv), `au_dela.py` l. 36 (composer), l. 176
  (poetry) et l. 205 (Pipfile), `autres.py` l. 67 (bundler).
- **Corpus** ([banc/inventaire_local.py](banc/inventaire_local.py),
  [resultats/local-racine-inventaire.txt](resultats/local-racine-inventaire.txt)) : 226 verrous sous
  `~/.cache/supply-chain-argo-l3/fermetures` et dans les scénarios de Hermeto, tous lus.
  - Entrées `local` qui portent un chemin : bundler 68, npm 47, yarn 32, uv 11, pnpm 9. Aucune de poetry, Pipfile ni composer.
  - Aucune n'est hors du dossier de son verrou, et toutes ont une forme simple.
  - Une seule est absente : `./scripts/eslint-rules` de react (yarn). Ce corpus ne garde que les verrous.

**Ce qu'un chemin hors des sources donne aujourd'hui** :
- Le SBOM déclare un composant interne (`supply-chain:internal`) dont le contenu n'est pas dans les sources.
- La construction lira ce dossier là où elle tourne.

C'est la classe des entrées `file` corrigée le 04/12 ([cadrage-chemins-file.md](cadrage-chemins-file.md)), sur un autre
type de source. Pour uv et bundler, closure est aujourd'hui **moins strict que Hermeto**.

## Règle proposée

Dans `closure.Read`, après chaque lecteur, comme `checkFile`.

- **Types visés** : uv (`uv`, `x-uv`), poetry, pipfile, composer, bundler.
- **Entrées visées** : celles de source `local` qui portent un chemin.
  - Le chemin est relatif au dossier du verrou dans ces cinq lecteurs, qui le recopient tel quel.
  - Sont écartés : l'entrée sans chemin (Pipfile sans `path`) et le marqueur `metapackage` de composer.
- **Contrôle** : celui de forme et de confinement de `checkFile`, avec les mêmes messages.
  - Chaque segment doit répondre à `^[A-Za-z0-9._@+-]+$`, sinon « local path not in a plain relative form ». Un chemin
    absolu ou vide est donc refusé.
  - Puis `common.Within(src, Join(paquet, chemin))` : liens suivis ; « path outside the sources » sinon.
  - `.` reste admis : racine de uv (`virtual = "."`), gem racine de bundler (`remote: .`).
- **Effet d'un refus** : il refuse toute la lecture. Par la façade, cela donne le code 5 sans `bom.json`.
- **Rien d'autre ne change** : sorties identiques pour une entrée admise, oracle et banc des lecteurs non touchés (`closure read`
  appelle les lecteurs directement).

**Pourquoi par type, et non pour toute entrée `local`** : le chemin d'une entrée `local` n'est pas toujours relatif au verrou.
- `jsLocal` (npm, pnpm, yarn) écrit un chemin pris depuis la racine, et ces lecteurs confinent déjà.
- golang écrit un chemin pris depuis la racine, déjà confiné.
- maven écrit `pom.xml`, et composer le mot `metapackage`.
- nuget et cargo n'écrivent pas de chemin.

Un contrôle générique testerait le mauvais chemin pour ceux-là.

**Choix de session, à valider par le propriétaire** :
- **Pas de contrôle d'existence** : un dossier `local` absent reste admis.
  - L'option choisie visait les chemins hors des sources.
  - ~~Le corpus réduit aux verrous (react) serait refusé.~~ *Correction du 2026-12-05, sur avis du conseiller* : faux pour
    ce chapitre. La seule entrée absente de l'inventaire (`./scripts/eslint-rules` de react) est du yarn, qui n'est pas
    parmi les cinq types visés. Le choix tient sans cet argument.
  - Hermeto admet l'absence lui aussi.
  - L'asymétrie existante est gardée : npm refuse un paquet sans `package.json` ; pnpm et yarn 1 l'admettent.
- **Un chemin vide est refusé** (forme), comme `file:` vide le 04/12.

## Prédictions

| N° | Prédiction |
|---|---|
| L1 | Variantes `dedans`, `point` et `absent` des sept cas (uv ×3, poetry, pipfile, composer, bundler) : code 0. `closure.json`, `bom.json` et `bom.spdx.json` sont identiques (`cmp`) à ceux du binaire `690d29fc`, avec `SOURCE_DATE_EPOCH` posé |
| L2 | Variantes `hors`, `lien`, `absolu` et `vide` des sept cas : refus. Le motif est « path outside the sources » pour `hors` et `lien`, et « plain relative form » pour `absolu` et `vide`. Pas de `bom.json` |
| L3 | npm, pnpm et yarn 1, témoins inchangés : `dedans` admis, `hors` refusé avec le même message qu'avant |
| L4 | Façade : bundler `dedans` donne le code 0 et un `bom.json` ; bundler `hors`, `lien`, `absolu` et `vide` donnent le code 5 sans `bom.json`. x-uv rend toujours le code 8 |
| L5 | Tests Go : chaque refus vérifié sur sa raison, chaque admission sur son absence d'erreur, pour les cinq types. Les tests existants passent sans retouche |
| L6 | Rejeu final : aucun KO. Banc des lecteurs, pièce R (43 sur 43), `chemins_file.sh` (8 sur 8) et `file_racine.sh` inchangés, car aucun verrou des corpus n'a de chemin `local` hors de son dossier |
| L7 | Hermeto 0.64.0, pour information : mêmes codes qu'avant code sur npm, x-uv et bundler |

## Limites connues avant code

- **Formes écrites à la main** : poetry `directory`, Pipfile `path` et composer `path` sont lus sur des verrous écrits à la
  main. Aucun verrou des corpus n'en porte, et aucun de ces outils n'est installé. Les formes elles-mêmes ne sont donc pas
  vérifiées face à l'outil qui les écrit.
- **cargo** : un chemin `path` de `Cargo.toml` n'est pas lu (le `Cargo.lock` n'en porte pas). Non couvert.
- **Constat à part, hors de ce chapitre** : dans le lecteur Pipfile, une entrée sans `git` ni `version` devient `local`. Mesuré
  avec `{"file": "https://example.org/x-1.0.tar.gz"}` : composant interne sans URL, rien de téléchargé, code 0. Une archive
  distante passe ainsi pour un paquet interne. C'est au propriétaire de dire s'il faut le traiter.
