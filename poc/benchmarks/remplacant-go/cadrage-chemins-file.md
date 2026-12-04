# Entrées `file` hors des sources : cadrage et prédictions

Écrit le 2026-12-04, entre le commit `34ba5e5b` (20:33:07Z) et son propre commit `a04b4354` (20:40:37Z), avant tout code. Décision du propriétaire : « Oui, corrige-le », en réponse à « Je corrige le
trou npm « file: hors projet » (refus, comme Hermeto) ? ». Constat : [verdicts-mandataire.md](verdicts-mandataire.md),
section « Constat hors périmètre ».

## Ce qui est lu

- **closure** : le lecteur npm (`internal/lockfiles/npm.go`, `jsURL`) range tout `resolved` qui commence par `file:`, `./`
  ou `../` en source `file`. Le chemin n'est pas contrôlé. Ensuite, `Closure.one` reprend une entrée `file` telle quelle :
  ni téléchargement ni contrôle, mais un composant dans le SBOM.
- **L'oracle `fermer.py`** (`verrous/javascript.py`, `_url`) fait de même. La correction écarte donc closure de l'oracle sur
  ce point.
- **Autres lecteurs** :
  - yarn 1 et yarn 2+ confinent déjà leurs entrées `file` au dossier du paquet (`common.Within`) ;
  - les entrées Python `path` d'uv (`python.go`) et `file` de `beyond_hermeto.go` ne sont pas contrôlées ;
  - le `vendor/` de Go est écrit par l'outil lui-même.
- **Hermeto 0.64.0**, sur le `package-lock.json` réécrit par `inject-files` : refus, code 3, `PathOutsideRoot`. Sa racine est
  le dossier des sources.
- **Corpus du rejeu** : une seule forme npm `file:`, `file:is-number-7.0.0.tgz`, dans le paquet (3 verrous de Hermeto).
- **Témoin « avant »** : sur `9ec7797f`, le verrou réécrit de setup-node passe la façade avec le code 0, 475 composants et
  0 fichier vérifié.
- **`closure read`** appelle les lecteurs directement (`cmd/closure/read.go`), pas `closure.Read`.
- **Base des chemins** : toutes les entrées `file` sont relatives au dossier du verrou. C'est vrai pour npm (`resolved`),
  pour yarn 1 (déjà confiné à ce dossier) et pour Python (`uv` source `path`, `poetry` source `file`).
- **Formes mesurées sur Hermeto 0.64.0** (avant 20:40:37Z), par un verrou d'une entrée dans `sub/` :
  - **admises** (code 0) : `file:x-1.0.0.tgz`, `file:../hors/…` (encore dans la racine), `file:~/…`,
    `file:%2e%2e/hors/…`, `file:..%2fhors/…`, `file:..\hors\…` ; Hermeto les prend au pied de la lettre, comme des noms dans
    la racine ;
  - **refusées** (code 3, `PathOutsideRoot`) : `file://hote/…` et `file:///etc/…`.
  - La lecture que npm fait de `~` et des `%` n'est pas mesurée.

## Ce que l'outil fera

Dans `closure.Read`, après chaque lecteur, toute entrée de source `file` est contrôlée, sauf deux cas déjà confinés : le
`vendor/` de Go et les zips de yarn 2+.
- **Règle, en deux temps** (leçon de la porte de `yarn.lock`) :
  - **forme exacte d'abord** : le chemin, pris relativement au dossier du paquet, doit être fait de segments
    `[A-Za-z0-9._@+-]+` séparés par `/`, `.` et `..` compris. Tout le reste est refusé : `~`, `%`, barre inverse, segment
    vide, chemin absolu. C'est plus strict que Hermeto, et la lecture qu'en ferait npm n'a pas à être devinée ;
  - **puis confinement** : le chemin doit rester dans la racine des sources (`common.Within(src, Join(paquet, chemin))`),
    liens suivis.
- **Sinon** : refus de toute la lecture, comme Hermeto. Code 5 par la façade, sans `bom.json`.
- **Lecteurs inchangés** : le banc des lecteurs face à l'oracle n'est pas touché. L'écart avec l'oracle porte sur
  `fetch`, et il sera écrit.

**Limites écrites d'avance** :
- les entrées `local` de `poetry` (type `directory`, `beyond_hermeto.go`) ne sont pas couvertes ;
- la décision du propriétaire visait npm ; la règle s'étend à toutes les entrées `file` (yarn 1, uv, poetry), parce
  qu'elles relèvent de la même classe.

## Prédictions

| N° | Prédiction |
|---|---|
| F1 | Le `package-lock.json` de setup-node réécrit par `inject-files` (`file:///cachi2/output/…`) est refusé par la façade (code 5, sans `bom.json`) et par `closure fetch` |
| F2 | `file:is-number-7.0.0.tgz` (dans le paquet) reste admis ; banc des lecteurs et pièce R inchangés (43 sur 43) |
| F3 | Tests unitaires. **Refusés** : `file:../../hors` (sortie de la racine), `file:///etc/passwd`, `file://hote/x`, `./../../x`, `file:~/x`, `file:%2e%2e/x`, `file:..%2fx`, `file:..\\x`, et un lien des sources qui pointe dehors. **Admis** : `file:../voisin/x.tgz`, resté dans la racine |
| F4 | Une entrée uv `path` hors de la racine est refusée (test unitaire) |
| F5 | `rejeu_final.sh` entier : inchangé, hormis le nouveau témoin |
