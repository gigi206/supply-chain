# Entrées `file` hors des sources : verdicts

Mesures du 2026-12-04 : code et tests commités à 20:42:06Z (`6eb30690`) ; banc des verrous réels, test poetry et appel direct de la façade ensuite, avant le commit final. Cadrage et prédictions commités avant le code
([cadrage-chemins-file.md](cadrage-chemins-file.md), `a04b4354`). Décision du propriétaire : « Oui, corrige-le ».

**Règle** (`checkFile`, appelée par `closure.Read` après chaque lecteur) : une entrée de source `file` doit avoir un chemin
simple, relatif au dossier de son verrou, qui reste dans la racine des sources une fois les liens suivis. Sinon, toute la
lecture est refusée. Le détail est dans le cadrage.

## Mesures

| N° | Résultat |
|---|---|
| F1 | Le `package-lock.json` de setup-node aux `resolved` réécrits en `file:///cachi2/output/deps/npm/…`, comme après `inject-files` (504 `resolved` réécrits), est refusé. Par la façade appelée directement : **code 5**, sans `bom.json`. Par konflux-build-cli : code 1 (son propre code de sortie), sans `bom.json` ni `.build-config.json` (témoin `npm-injecte` de `konflux_temoins.sh`). Par `closure fetch` seul : code 1, « local path not in a plain relative form ». Avant la correction (`9ec7797f`) : code 0, 475 composants, 0 fichier vérifié |
| F2 et F5 | Rejeu final sur `6eb30690`, de 20:42:09Z à 21:04:58Z, binaire `278e8a92` ([resultats/rejeu-final-11.log](resultats/rejeu-final-11.log)). Comparé au rejeu 10 (heures et dossiers neutralisés), seule ligne nouvelle : `OK npm-injecte`. Banc des lecteurs, pièce R (43 sur 43) et autres bancs inchangés ; `file:is-number-7.0.0.tgz` reste admis. Le commit final n'ajoute que des tests (`closure_test.go`), le banc `chemins_file.sh` et des documents : le binaire recompilé par la commande du rejeu a la même empreinte `278e8a92`, et `chemins_file.sh` a été joué avec lui ([resultats/chemins-file-1.txt](resultats/chemins-file-1.txt), 8 sur 8) |
| F3 | Test `TestReadFileEntries`, chaque refus vérifié sur sa raison. **Admis** : `file:x-1.0.0.tgz`, `file:./x-1.0.0.tgz`, `file:../voisin/x-1.0.0.tgz`. **Refusés pour la forme** : `file:///etc/passwd`, `file://hote/x.tgz`, `file:~/x.tgz`, `file:%2e%2e/x.tgz`, `file:..%2fx.tgz`, `file:..\x.tgz`, `file:a//x.tgz`, `file:`. **Refusés hors des sources** : `file:../../hors/x.tgz`, `./../../x.tgz`, et `file:lien/passwd` (lien des sources vers `/etc`) |
| F4 | uv : `source = { path = "../../hors/a-1.0.tar.gz" }` est refusé « outside the sources » (même test) |
| Par producteur | Sur de vrais verrous, par `closure.Read` ([banc/chemins_file.sh](banc/chemins_file.sh), `closure fetch` sous `unshare -rn`, la lecture précédant tout téléchargement). yarn 1 (`yarn_classic_e2e`, formes `file:` et `./`), pnpm (`pnpm_e2e_v10`, `tarball: file:`) et uv (`uv_sdist_only_sources`, `path`) : l'original passe la lecture et ne s'arrête qu'aux téléchargements, faute de réseau ; le même chemin envoyé en `../../../hors/` est refusé « path outside the sources ». poetry, absent des corpus : test unitaire, `dist/a-1.0.tar.gz` admis, `../../hors/…` et `/etc/passwd` refusés. Le second appel de `jsURL` dans le lecteur yarn (protocoles http et git de yarn 2+) ne produit pas d'entrée `file` |

## Écarts

- **Avec l'oracle `fermer.py`** : voulu, écrit dans le README du module. Le banc des lecteurs n'est pas touché, car
  `closure read` appelle les lecteurs directement.
- **Avec Hermeto 0.64.0** : plus strict. Hermeto admet `~`, `%2e%2e`, `%2f` et la barre inverse comme des noms (mesuré). Ce
  que npm en ferait n'est pas mesuré, et closure les refuse.
- **Étendue** : la décision visait npm. La règle couvre toutes les entrées `file` (yarn 1, uv, poetry), parce qu'elles
  relèvent de la même classe.

## Limites

- **Ce qui est corrigé** : un chemin hors de la racine, ou de forme non simple, est refusé.
- **Ce qui restait** : une entrée `file` restée dans la racine était reprise sans contrôle d'existence ni d'empreinte,
  alors que son composant porte dans le SBOM l'empreinte du verrou. Hermeto non plus ne contrôle rien : il a rendu le code 0
  sur `file:../hors/…` resté dans la racine, avec le fichier absent. Mais il n'écrit pas d'empreinte pour ces composants
  (mesuré ensuite).
  - **Levée le 2026-12-04** : existence et empreintes sont désormais contrôlées
    ([cadrage-file-racine.md](cadrage-file-racine.md), [verdicts-file-racine.md](verdicts-file-racine.md)).
- Les entrées `local` de poetry (type `directory`) ne sont pas couvertes.
- Un chemin de forme simple qui ne contient ni `%` ni `~` est cru tel que closure le lit.
