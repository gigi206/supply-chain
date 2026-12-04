# Entrées `file` hors des sources : verdicts

Mesures du 2026-12-04, après 20:40Z (`date -u`). Cadrage et prédictions commités avant le code
([cadrage-chemins-file.md](cadrage-chemins-file.md), `a04b4354`). Décision du propriétaire : « Oui, corrige-le ».

**Règle** (`checkFile`, appelée par `closure.Read` après chaque lecteur) : une entrée de source `file` doit avoir un chemin
simple, relatif au dossier de son verrou, qui reste dans la racine des sources une fois les liens suivis. Sinon, toute la
lecture est refusée. Le détail est dans le cadrage.

## Mesures

| N° | Résultat |
|---|---|
| F1 | Le `package-lock.json` de setup-node aux `resolved` réécrits en `file:///cachi2/output/deps/npm/…`, comme après `inject-files` (474 entrées), est refusé. Par konflux-build-cli : code 1, sans `bom.json` ni `.build-config.json` (témoin `npm-injecte` de `konflux_temoins.sh`). Par `closure fetch` seul : code 1, « local path not in a plain relative form ». Avant la correction (`9ec7797f`) : code 0, 475 composants, 0 fichier vérifié |
| F2 | Voir le rejeu final ci-dessous |
| F3 | Test `TestReadFileEntries`, chaque refus vérifié sur sa raison. **Admis** : `file:x-1.0.0.tgz`, `file:./x-1.0.0.tgz`, `file:../voisin/x-1.0.0.tgz`. **Refusés pour la forme** : `file:///etc/passwd`, `file://hote/x.tgz`, `file:~/x.tgz`, `file:%2e%2e/x.tgz`, `file:..%2fx.tgz`, `file:..\x.tgz`, `file:a//x.tgz`, `file:`. **Refusés hors des sources** : `file:../../hors/x.tgz`, `./../../x.tgz`, et `file:lien/passwd` (lien des sources vers `/etc`) |
| F4 | uv : `source = { path = "../../hors/a-1.0.tar.gz" }` est refusé « outside the sources » (même test) |

## Écarts

- **Avec l'oracle `fermer.py`** : voulu, écrit dans le README du module. Le banc des lecteurs n'est pas touché, car
  `closure read` appelle les lecteurs directement.
- **Avec Hermeto 0.64.0** : plus strict. Hermeto admet `~`, `%2e%2e`, `%2f` et la barre inverse comme des noms (mesuré). Ce
  que npm en ferait n'est pas mesuré, et closure les refuse.
- **Étendue** : la décision visait npm. La règle couvre toutes les entrées `file` (yarn 1, uv, poetry), parce qu'elles
  relèvent de la même classe.

## Limites

- Les entrées `local` de poetry (type `directory`) ne sont pas couvertes.
- Un chemin de forme simple qui ne contient ni `%` ni `~` est cru tel que closure le lit.
