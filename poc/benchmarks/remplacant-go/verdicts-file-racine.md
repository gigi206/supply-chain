# Entrées `file` restées dans la racine : verdicts

Mesures du 2026-12-04 (`date -u`). Le cadrage et les prédictions ont été commités avant le code
([cadrage-file-racine.md](cadrage-file-racine.md), `d8c6bb52`, 22:37:52Z). Le code, les tests et le banc sont dans
`7839b865` (22:41:54Z). Décision du propriétaire : « Entrées file racine ».

**Règle** (`checkFile`, appelée par `closure.Read`) : forme, puis confinement, puis existence, puis empreintes.
- Le chemin trouvé doit exister.
- Un dossier n'est admis que sans empreinte.
- Tout ce qui n'est ni fichier ni dossier est refusé.
- Chaque empreinte du verrou doit correspondre au fichier, les faibles comprises, sans en exiger une forte.
- Un refus refuse toute la lecture.

**Invariant** : une empreinte écrite pour une entrée `file` a été vérifiée sur les octets présents dans les sources.

## Mesures

Banc [banc/file_racine.sh](banc/file_racine.sh), de 22:41:00Z à 22:41:20Z, binaire `2a368b99`, sortie
[resultats/file-racine-1.txt](resultats/file-racine-1.txt) : **47 OK, aucun KO**. La référence est le même banc joué avec le
binaire d'avant, `8f2df7ab`.

| N° | Résultat |
|---|---|
| G1 | Variante `ok` : code 0 pour les cinq gestionnaires. `closure.json`, `bom.json` et `bom.spdx.json` sont identiques (`cmp`) à ceux du binaire d'avant, une fois `SOURCE_DATE_EPOCH` posé : au premier passage, seule la date `created` du SPDX différait. Les `bom.json` de la façade `ok` (npm et yarn 1) sont identiques à ceux de la référence |
| G2 | Variante `absent` : refus pour les cinq, au motif « local file missing » |
| G3 | Variante `altere` : refus pour npm, pnpm, yarn 1 et uv, au motif « digest mismatch » (sha512, sha512, sha1, sha256). poetry est admis (code 0), comme prédit : c'est la limite écrite |
| G4 | Variante `dossier` : refus pour npm, pnpm, yarn 1 et uv, au motif « is a directory, the lockfile's digest cannot be checked ». poetry est admis, comme prédit |
| G5 | Façade, npm et yarn 1 : `ok` donne le code 0 et un `bom.json` ; `absent`, `altere` et `dossier` donnent le code 5, sans `bom.json`. **Prédiction fausse pour pnpm** : la façade rend le code 8 dans les quatre variantes, avant comme après (« entries outside the npm registry (tarball, git, directory) are not served by closure »). La façade ne sert aucune entrée pnpm hors registre, donc le nouveau contrôle n'y est pas atteint. Le banc l'attend désormais comme témoin inchangé |
| G6 | Tests : `TestFileEntriesExistenceAndDigests`, 16 cas, chaque refus vérifié sur sa raison. **Refusés** : archive absente (npm, uv, poetry) ; sha512 faux ; lien interne vers une archive fausse ; sha1 seul faux ; sha1 juste avec un sha512 faux ; sha256 faux (uv) ; dossier avec empreinte ; tube nommé. **Admis** : sha512 juste ; lien interne vers une archive juste ; sha1 seul juste ; sha256 juste ; poetry présent ; poetry dossier sans empreinte. Dans `TestReadFileEntries`, les cas admis ont maintenant leur archive, avec la vraie empreinte. Les refus de forme et de confinement gardent leurs messages |
| G7 | Rejeu final sur `7839b865`, de 22:41:57Z à 23:11:46Z, binaire `690d29fc` ([resultats/rejeu-final-13.log](resultats/rejeu-final-13.log)). Aucun KO. Comparé au rejeu 12 (heures, dossiers et empreintes neutralisés), seules diffèrent : les lignes du nouveau banc (32 OK, sans référence ni KO ; Hermeto en information) ; le commit du rejeu ; les deux « source : commit » de `konflux_e2e.sh`, qui changent à chaque rejeu (10, 11 et 12 en avaient déjà d'autres). `chemins_file.sh` donne 8 sur 8, `yarn_classic_e2e` reste égal à l'oracle, la pièce R reste à 43 sur 43 et les 16 paquets de tests Go passent. Le commit qui suit n'ajoute que des documents |
| Hermeto 0.64.0 | Pour information, sur les mêmes projets : code 0 et `bom.json` écrit dans les 12 cas npm, pnpm et `x-uv` |

## Écarts

- **Avec l'oracle `fermer.py`** : voulu ; il reprend une entrée `fichier` sans contrôle. Le banc des lecteurs n'est pas
  touché, car `closure read` appelle les lecteurs directement.
- **Avec Hermeto 0.64.0** : plus strict. Hermeto ne contrôle ni existence ni empreinte, mais il n'écrit pas non plus
  d'empreinte pour ces composants.
- **Choix de session, validés par le propriétaire** : « Je valide » (2026-12-04, relevé à 23:13:22Z), en réponse à « Tu
  valides les deux choix de session des entrées file ? » :
  - un dossier avec une empreinte est refusé. Ce n'est pas mesuré sur yarn 1, faute de yarn 1.22 ;
  - les empreintes faibles sont vérifiées, sans exiger de forte.

## Limites

- **poetry** : son lecteur ne garde pas le `hash` de `files` pour une source `file`. Une archive poetry altérée, ou
  remplacée par un dossier, reste admise ; seule son absence est refusée.
- **Par la façade**, le contrôle n'est atteint que pour npm et yarn 1. pnpm hors registre et `x-uv` n'y sont pas servis, et
  Hermeto ne lit pas poetry. Pour pnpm, uv et poetry, il passe par `closure fetch`.
- **yarn 1** n'a pas d'oracle Hermeto : Hermeto lance yarn 1.22, absent du cache corepack.
- Le contrôle porte sur l'état des sources au moment de la lecture.
