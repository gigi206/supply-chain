# Formes d'entrée de Pipfile.lock : verdicts

Mesures du 2026-12-05 (`date -u`). Le cadrage et les prédictions ont été commités avant le code
([cadrage-pipfile-formes.md](cadrage-pipfile-formes.md), `25d866bb`, 10:07:51Z). Le code, les tests et le banc corrigé sont
dans `8346287e` (10:10:28Z). Décision du propriétaire : « Oui pipfile d'abord » (relevé à 09:58:18Z).

**Règle** (lecteur `pipfile` de `internal/lockfiles/beyond_hermeto.go`) :
- **Inchangé** : les branches `git` et `version`.
- **`path` seul**, s'il est une chaîne : entrée `local`, comme avant. `checkLocal` la contrôle (chapitre local).
- **`file` seul** (`pipfileFile`) :
  - une URL `http` ou `https` avec un hôte devient une entrée `url`, avec ses `hashes` ;
  - toute autre valeur devient une entrée `file`, que `checkFile` confine, contrôle et vérifie ;
  - plusieurs valeurs d'un même algorithme sont refusées (« several digests ») ;
  - l'entrée garde les propriétés de sa section.
- **Toute autre forme** est refusée : « Pipfile.lock: unexpected form for <nom>: <clés> ».

## Mesures

Banc [banc/pipfile_formes.sh](banc/pipfile_formes.sh), binaire `a30e1624`. Il a été construit depuis l'arbre que `8346287e`
commite ensuite.

- **Première passe** ([resultats/pipfile-formes-1.txt](resultats/pipfile-formes-1.txt), de 10:09:19Z à 10:09:27Z) : 8 KO,
  tous dus au banc, pas au code.
  - Le banc attendait un code non nul de `closure read`. Or `closure read` appelle le lecteur seul et rend un refus en JSON
    (`"kind": "refusal"`) avec le code 0.
  - Les contrôles de `checkFile` n'ont lieu qu'au fetch, et le banc les cherchait à la lecture.
  - Dans chacun de ces 8 cas, le refus a bien eu lieu, avec le motif attendu, au fetch (code 1, sans `bom.json`).
  - Les critères sont corrigés dans le même commit que le code, sans retoucher le code.
- **Seconde passe**, banc corrigé ([resultats/pipfile-formes-2.txt](resultats/pipfile-formes-2.txt), de 10:09:45Z à
  10:09:53Z) : **18 OK, aucun KO**, une ligne d'information (`file-http`).
- **Témoin** : le banc corrigé, joué avec le binaire d'avant `ab0bdc70`
  ([resultats/pipfile-formes-temoin.txt](resultats/pipfile-formes-temoin.txt)), donne **13 KO**. Ce sont exactement les
  13 formes de l'écart ; les 5 témoins sont OK.
  - Le message du commit `25d866bb` dit « 14 KO » : c'est une erreur de compte, la sortie de référence en porte 13.

| N° | Résultat |
|---|---|
| F1 | Témoins `version`, `path`, `path-dev`, `git` et `git-sans-ref` : `read.json` identique (`cmp`) à la référence, mêmes codes (0 1, 0 0, 0 0, 0 2, 0 2), `bom.json` identique quand il existe (5 sur 5) |
| F2 | `hg`, `vide`, `markers`, `index` et `file-et-path` sont refusés par le lecteur (« unexpected form for x: ['hg', 'ref'] », etc.), et `file-double` aussi (« several digests »). Fetch en code 1, sans `bom.json` (6 sur 6). Le refus sort du lecteur, pas de `closure read` en code non nul : voir la première passe |
| F3 | `file-https` : entrée `url`, refusée au fetch (« URL outside the reviewed list »), sans marque interne. `file-https-nu` : entrée `url`, refusée au fetch (« no digest in the lockfile »), sans marque interne |
| F4 | `file-relatif` : entrée `file`, code 0, sans marque interne. `file-relatif-faux` : entrée `file`, refusée au fetch (« sha256 digest mismatch »), sans `bom.json`. `file-fileurl` : entrée `file`, refusée au fetch (« plain relative form »), sans `bom.json`. Comme pour F2, ces refus ont lieu au fetch, pas dans `closure read` |
| F5 | Réseau réel : `file-pypi` donne le code 0 ; `pip/cfgv-3.5.0.tar.gz` de sha256 `d5b10343…` est téléchargé, sans marque interne. `file-pypi-faux` : refusé au fetch (« digest mismatch »), aucun fichier `pip/` |
| F6 | `TestPipfileForms`, 22 formes, chacune vérifiée sur son genre de source, son URL et `dev`, ou sur la raison de son refus. `TestLocalEntriesConfined` est retouché comme annoncé : l'entrée `{"editable": true}` est désormais refusée (« unexpected form ») ; le `metapackage` de composer reste admis. Les 16 paquets de tests Go passent. **Témoin** : avec l'ancien lecteur remis un instant, les deux tests échouent 20 fois, exactement les cas qui changent. Un premier jet du test attendait un refus pour `../x-1.0.tar.gz` ; depuis `p`, c'est la racine des sources. C'est le test qui était faux, corrigé en `../../` avant le commit |
| F7 | Rejeu final sur `8346287e`, de 10:10:33Z à 10:35:34Z, binaire `a30e1624`, le même que celui du banc ([resultats/rejeu-final-15.log](resultats/rejeu-final-15.log)). **Aucun KO.** Comparé au rejeu 14 (heures, dossiers, empreintes et noms temporaires neutralisés), seules diffèrent : le commit du rejeu ; les deux « source : commit » de `konflux_e2e.sh` ; une durée de yarn ; la ligne « fin code 0 » que la commande du rejeu 14 avait ajoutée au journal (lue : « fin code 0 2026-12-04T23:51:38Z » en dernière ligne) ; les 19 lignes du nouveau banc (13 OK, 5 témoins et `file-http` en information, sans référence). Les 16 paquets de tests Go passent ; la pièce R reste à 43 sur 43 ; « 432 fichiers : 432 valeurs égales » (l. 7, la mesure que F7 nommait « lecteurs »), lecteurs (251 cas, 0 écart), altérations (13 980 cas, 0 écart), `chemins_file.sh`, `file_racine.sh` et `local_racine.sh` sont identiques au rejeu 14 |

**`file-http`**, mesuré sans prédiction : entrée `url`. Le fetch la refuse (« URL outside the reviewed list ») ; elle n'est
pas marquée interne.

## Écarts

- **Avec l'oracle `fermer.py`** : voulu. L'oracle garde l'entrée `local` sans URL. Le banc des lecteurs n'en voit rien : le
  seul `Pipfile.lock` des corpus ne porte que des `version`, et aucune des 60 altérations n'est touchée (mesuré avant code).
- **Hermeto 0.64.0** ne lit pas Pipfile.
- **Choix de session, validés par le propriétaire** : « Ok » (2026-12-05, relevé à 11:08:18Z), en réponse à « Tu valides ces trois choix, ou tu préfères que `file` soit refusé lui aussi au lieu d'être téléchargé ? », après l'avis du
  conseiller :
  - une forme inconnue est refusée, au lieu d'être déclarée interne ;
  - `file` est servi, au lieu d'être refusé ;
  - plusieurs empreintes d'un même algorithme sont refusées.

## Limites

- **Format lu, non exécuté** : le format de pipenv est lu sur `main` (2026.12.4), non exécuté ; pipenv n'est pas installé.
- **Verrous écrits à la main**, sauf l'URL et le sha256 de `cfgv`.
- **Façade** : elle ne sert pas `pipfile`.
- **Constat à part, hors de ce chapitre** : une entrée `path` de `develop` perd la propriété `dev`, comme dans l'oracle. *Correction du 2026-12-05* : corrigé par le chapitre suivant ([verdicts-local-dev.md](verdicts-local-dev.md)).
- **Constat à part, non mesuré** : les branches `git` et `version` passent avant les autres. Une entrée qui porte aussi `file`
  ou `path` les voit ignorés, et ce que pipenv ferait d'une telle entrée n'est pas connu.
