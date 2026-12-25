# N-mutations : chaque refus de closure est-il tenu par un essai ?

Témoin prévu par le [cadrage](README.md) (section 6) et resté non joué dans l'[ADR 0009](../../../docs/adr/0009-remplacant-hermeto-go.md). Préparé le 2026-12-25 après « Continue » du propriétaire. À sec : ni VM, ni cluster, ni réseau. **Le code de closure n'est pas modifié**, seulement une copie.

## Méthode

- [`instrumenter.go`](banc/mutations/instrumenter.go) pose une garde numérotée devant chaque instruction qui fabrique une erreur. Une seule compilation sert à tous les essais ; une variable d'environnement choisit le refus neutralisé.
- [`mutations.py`](banc/mutations/mutations.py) reprend le périmètre de `mutations.py` de `fermer.py` : les essais unitaires, puis le corpus des lecteurs avec ses altérations.
- [`jouer.sh`](banc/mutations/jouer.sh) enferme le tout : seul le dossier de travail est inscriptible, aucun réseau, 12 Go de mémoire au plus.

**942 refus** sont comptés, avant toute mesure de survie. Hors champ :
- `return err`, qui transmet une erreur déjà faite ;
- les erreurs nommées au niveau du paquet (2) ;
- deux refus affectés par « := » (`before.go`:613, `network.go`:155).

**Ce que ce témoin ne dit pas** : les bancs de récupération de `rejeu_final.sh` ne sont pas joués avec les mutants (plus d'une heure par passage). Un survivant est un refus sans essai **dans ce périmètre**. Ce n'est ni un défaut de closure, ni un refus inutile.

## Prédictions (écrites avant la mesure)

- **MU-1** : le binaire compilé du dépôt est `a1f65bbb…`, celui en vigueur. Confiance haute.
- **MU-2** : sans mutant, les essais passent et les lecteurs rendent la même chose que ce binaire, sur tous les cas (14 231 attendus, plus ceux sans oracle). Un mutant inexistant ne change rien. Confiance haute. **Sinon, la mesure ne vaut rien.**
- **MU-3** : `go test` tue entre 35 et 60 % des refus. Confiance moyenne.
- **MU-4** : avec les lecteurs, au moins 70 % des refus d'`internal/lockfiles` sont tenus. Confiance moyenne.
- **MU-5** : les survivants se concentrent dans `internal/closure`, que seuls les bancs de récupération exercent. Confiance haute.
- **MU-6** : N-mutations **n'est pas tenu** au sens du cadrage (« chaque refus »), contrairement aux 177 sur 177 de `fermer.py`. Confiance haute.

**Premier lancement arrêté** (2026-12-25T22:55:56Z) : un essai d'`internal/closure` échouait sans aucun mutant. Cause : l'outil ne copiait pas `banc/`, que `maven_test.go` lit à côté du module. Outil corrigé, prédictions inchangées. Vu avant l'arrêt : MU-1 (`a1f65bbb…`) et le compte des refus atteints ; aucun verdict de mutant.

**Deuxième lancement arrêté** (2026-12-25T22:57:12Z à 22:59:52Z) : base verte, puis un mutant d'`internal/closure` a pris 12 Go, et le noyau a arrêté tout le groupe. Chaque processus est désormais borné à 4 Go (16 Go en tout) ; dépasser compte comme « tué ». Prédictions inchangées, mais **MU-3 paraît déjà fausse** : les essais Go n'atteignent que 276 refus sur 942.

**Troisième lancement arrêté** (2026-12-25T23:00:19Z à 23:14Z) : le témoin des lecteurs rendait 1 différence sur 600 avec un mutant inexistant. Cause : un refus de chemin cite un dossier voisin, qui porte le numéro de l'ouvrier du banc. closure n'est pas instable : 600 cas relus 12 fois avec le seul binaire du dépôt ne varient que par ce chemin. Comparaison corrigée. Vu avant l'arrêt : `go test` tue 237 refus sur 942 (25 %), donc **MU-3 est fausse**. Limites ramenées à 2 Go par processus et 6 Go en tout, pour laisser la mémoire à la brique 16.

**Quatrième lancement arrêté** (2026-12-25T23:17:37Z) : sans mutant, les essais d'`internal/xz` échouent sous 2 Go d'adresses. Retour à 4 Go par processus, 6 Go en tout.
