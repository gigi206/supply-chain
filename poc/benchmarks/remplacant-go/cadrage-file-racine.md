# Entrées `file` restées dans la racine : cadrage et prédictions

Écrit le 2026-12-04 après `f6d85158`, avant tout code ; mesures préalables terminées à 22:37:19Z (`date -u`). Décision du
propriétaire : « Entrées file racine », en réponse à « Que fait-on ensuite pour closure ? ». Limite d'origine :
[verdicts-chemins-file.md](verdicts-chemins-file.md), section « Limites ».

## Constat mesuré

- **closure**, binaire `8f2df7ab` compilé depuis `f6d85158`. Les projets minimaux de
  [banc/file_racine.py](banc/file_racine.py) ont une seule entrée `file`, sous `vendor/`, et aucune dépendance de registre.
  - `closure fetch` rend le code 0 pour les 20 cas : npm, pnpm, yarn 1, uv et poetry, chacun avec l'archive présente,
    absente, altérée (même contenu, recompressé), ou remplacée par un dossier
    ([resultats/file-racine-avant.txt](resultats/file-racine-avant.txt)).
  - Le `bom.json` porte l'empreinte du verrou (par exemple le SHA-512 `e350a27e…` d'is-number), même quand l'archive est
    absente.
  - La façade fait de même sur npm absent : code 0, `bom.json` écrit avec le SHA-512 du verrou. `x-uv` n'est pas servi par
    la façade (code 8), et Hermeto ne lit pas poetry : ces deux types n'atteignent le contrôle que par `closure fetch`.
- **Hermeto 0.64.0**, sur les mêmes projets, sous `unshare -rn`, en dépôt git avec `origin` : code 0 pour npm, pnpm et
  `x-uv`, dans les quatre variantes. Son `bom.json` ne porte **aucune** empreinte pour ces composants : le purl est rattaché
  au dépôt (`vcs_url`). Il ne vérifie donc rien, mais il n'affirme rien non plus.
  - Lu dans son code : npm et uv ne téléchargent rien pour une source locale.
  - yarn 1 n'est pas mesuré : Hermeto lance yarn 1.22, absent du cache corepack. Installer yarn 1.22 demanderait ton accord.
- **L'oracle `fermer.py`** reprend une entrée `fichier` telle quelle (`une`, ligne 859). Le contrôle écarte donc closure de
  l'oracle.
- **Corpus** ([banc/inventaire_file.py](banc/inventaire_file.py),
  [resultats/file-racine-inventaire.txt](resultats/file-racine-inventaire.txt)) : 106 verrous sous
  `~/.cache/supply-chain-argo-l3/fermetures` et dans les scénarios de Hermeto, tous lus.
  - Ils portent 8 entrées `file`, et **toutes** leurs empreintes sont exactes : 5 is-number en sha512, localpkg en sha256,
    boxen et is-buffer en sha1 seul.
  - Trois de ces archives sont des liens vers un scénario voisin, hors du dossier du verrou : `npm_multiple_packages`,
    `npm_smoketest_lockfile3` et `pnpm_e2e_v11`. Le confinement actuel les refuse déjà, et le rejeu ne les récupère pas.
  - Le rejeu récupère yarn_classic_e2e (`diff_fermetures.py`, `pieces_e.sh`) et lit pnpm_e2e_v10 et uv_sdist_only_sources
    (`chemins_file.sh`).

Le défaut, dit simplement : closure écrit dans son SBOM une empreinte qu'il n'a jamais vérifiée.

## Ce que l'outil fera

**Invariant** : une empreinte écrite pour une entrée `file` a été vérifiée sur les octets présents dans les sources.

Le contrôle est ajouté à `checkFile`, dans `closure.Read`, à la suite des deux temps existants. L'ordre est :
1. **forme** (inchangé) ;
2. **confinement** (inchangé). Le chemin rendu par `common.Within`, liens suivis, est celui qui est contrôlé ensuite ;
3. **existence** :
   - absent : refus ;
   - dossier : admis s'il n'a pas d'empreinte, refusé s'il en a une ;
   - ni fichier ni dossier (tube, périphérique) : refus ;
4. **empreintes**, pour un fichier : **chaque** empreinte donnée par le verrou doit correspondre, les faibles comprises. Le
   sha1 seul de yarn 1 est donc vérifié, sans que sa faiblesse soit jugée. C'est voulu : `digest.Verify` exige au moins une
   empreinte forte, il n'est donc pas utilisé. Sans empreinte, rien ne change : le motif « sans empreinte » reste, comme
   aujourd'hui.

**Un refus** refuse toute la lecture, comme le confinement : code 5 par la façade, sans `bom.json`.

**Les sorties ne changent pas** : `SHA256` reste vide dans `one()`. Pour une entrée admise, `closure.json`, `bom.json` et
`bom.spdx.json` restent identiques octet pour octet.

**Inchangés** :
- les lecteurs ;
- `closure read` (banc des lecteurs) ;
- le `vendor/` de Go et les zips de yarn 2+.

**Choix de session**, à valider par le propriétaire :
- **l'écart avec l'oracle et avec Hermeto** : les deux rendent le code 0 ;
- **un dossier avec une empreinte est refusé**. Ce n'est pas mesurable sur yarn 1, faute de yarn 1.22 ;
- **les empreintes faibles sont vérifiées, sans exiger de forte.**

**Limites écrites d'avance** :
- **poetry** : son lecteur ne garde pas le `hash` de `files` pour une source `file`. Une archive poetry altérée, ou remplacée
  par un dossier, reste donc admise ; seule son absence est refusée.
- **yarn 1** : pas d'oracle Hermeto.
- Le contrôle porte sur l'état des sources au moment de la lecture.

## Prédictions

| N° | Prédiction |
|---|---|
| G1 | `file_racine.sh`, variante `ok` : code 0 pour les cinq gestionnaires. `closure.json`, `bom.json` et `bom.spdx.json` identiques (`cmp`) à ceux du binaire `8f2df7ab` |
| G2 | Variante `absent` : refus pour les cinq, au motif « absent » |
| G3 | Variante `altere` : refus pour npm, pnpm, yarn 1 et uv, au motif « empreinte fausse ». poetry : admis, code 0 (limite) |
| G4 | Variante `dossier` : refus pour npm, pnpm, yarn 1 et uv, au motif « dossier avec empreinte ». poetry : admis (limite) |
| G5 | Façade (npm, pnpm, yarn 1) : `ok` donne le code 0 ; `absent`, `altere` et `dossier` donnent le code 5, sans `bom.json` |
| G6 | Tests unitaires (`TestReadFileEntries`). **Refusés** : archive absente ; sha512 faux ; sha1 faux ; une empreinte juste et une fausse ; dossier avec empreinte ; tube nommé. **Admis** : archive juste, en sha512 ou en sha1 seul ; dossier sans empreinte ; lien interne vers une archive juste. Les refus de forme et de confinement gardent leurs messages |
| G7 | `rejeu_final.sh` entier sur le commit final : rien ne change, hormis les lignes du nouveau banc. `chemins_file.sh` donne 8 sur 8, `diff_fermetures.py` ne change pas sur yarn_classic_e2e, et la pièce R reste à 43 sur 43 |
