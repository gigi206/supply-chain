# Rejeu de zéro « go-amont », B4 : banc de republication de l'archive Go, prédictions (2026-12-01T08:58:22Z)

Après « ok on continue ? », à sec, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte, sans VM, sans
cluster et sans le vrai Zot. Le banc utilise un Zot jetable 2.1.22, en http sur `127.0.0.1:5079`, dans
`~/.cache/supply-chain-poc/rejeu-go-amont/b4-banc`. Aucune clé ni aucun compte n'est lu, et rien n'est lu sous
`~/.cache/supply-chain-poc/07d/`. Script : [rejeu-go-amont-b4-banc.sh](rejeu-go-amont-b4-banc.sh). Journal :
`rejeu-go-amont-b4-banc.log`, jamais réécrit.

## Pourquoi

B4 republie `entrees/builders/go@sha256:2dfbca42…`. La pipeline `builder-sbuild` (`271dbb2f`, B5b) le référence par digest
dans son contenu signé. Il faut donc retrouver exactement ce digest, sinon la pipeline signée ne trouve plus son archive. La
logique est celle de `entree-go.sh` (`local` puis `publier`), mais le script frère ne peut pas l'appeler tel quel : il écrit
sous `~/.cache/supply-chain-poc/07d/entree-go` et lit `digest-local` entre les deux étapes. B5 a montré que le digest d'un
bundle de tkn dépend du fuseau. Ici, `oras` reçoit une date de création fixe (`CREE`), et la configuration est vide : le digest
ne devrait pas en dépendre.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (6) | outils et entrée | oras 1.3.6, zot `v2.1.22-0-g6bbc7e5`, `SOURCE_DATE_EPOCH` et `TZ` absentes ; archive de `10/telechargements` : sha256 `9849f4e0…` (`GO_SHA`), 66 999 944 octets |
| B (8) | `pousser` extraite de `entree-go.sh` | contenue telle quelle ; 6 constantes en ligne exacte (`V`, `GO_SHA`, `DEPOT`, `TAG`, `TYPE`, `CREE`) ; ni `TZ` ni `date` dans la fonction |
| C (4) | lecteurs de l'attendu | `builder-go.sh` l. 40, `pipeline-go.sh` l. 60, `builder-sbuild.signee.yaml` l. 238, `entree-go-publier.log` : une fois chacun |
| L (5) | deux layouts OCI, TZ absente | digest `2dfbca42…` deux fois, une couche, digest de couche = `GO_SHA`, type `…go-archive.v1.tar+gzip` |
| H (3) | Zot jetable, TZ absente | deux poussées à `2dfbca42…`, archive tirée par digest égale à l'originale |
| P (1) | TZ=Europe/Paris | `2dfbca42…` |
| U (1) | TZ=UTC | `2dfbca42…` aussi : aucun champ ne dépend du fuseau |

Bilan prédit : 28 OK, 0 KO. Durée : moins d'une minute. Place : moins de 300 Mio (deux layouts et un registre d'environ 64 Mio
chacun, plus la copie tirée).

## Critère

- 28 OK : B4 est tenue à sec. Le script frère reprend `pousser` et les constantes de `entree-go.sh`, avec son propre dossier.
  Il compare chaque digest à `2dfbca42…`, épinglé en citant `entree-go-publier.log`, plutôt qu'à un `digest-local` laissé
  sous `07d/`.
- Un digest différent sous TZ absente ou Europe/Paris est un constat : la pipeline signée `271dbb2f` ne trouverait plus son
  archive. Aucun attendu n'est ajusté après coup.
- Un digest différent sous UTC n'est pas bloquant, puisque le script frère fixe `TZ=Europe/Paris`. Il est consigné comme une
  seconde dépendance au fuseau.

Non couvert : TLS, authentification et compte `poc-ecriture` du vrai Zot ; tirage de l'archive dans le cluster par la tâche
`preparer-builder`.

## Résultat (note de 2026-12-01T08:59:05Z)

Passage unique lancé à 08:58:48Z sur le dépôt `609f7a89`. Journal : [rejeu-go-amont-b4-banc.log](rejeu-go-amont-b4-banc.log).
Bilan : 28 OK, 0 KO, sortie 0, comme prédit.

- L et H : le digest `2dfbca42…` est retrouvé dans deux layouts OCI et dans deux poussées vers le Zot jetable. L'archive
  tirée par digest est égale à l'originale (`9849f4e0…`).
- P et U : même digest sous `TZ=Europe/Paris` et sous `TZ=UTC`. B4 ne dépend pas du fuseau, contrairement à B5.
- C : les quatre lecteurs de l'attendu sont dans git. Parmi eux, la pipeline signée `271dbb2f` (l. 238), dont la tâche
  `preparer-builder` tire l'archive par digest (`oras pull`, l. 54).
- Durée : 2 s. Place : 256 Mio pour le banc (prédit : moins de 300 Mio), dont 64 Mio pour le registre. Le Zot jetable est
  arrêté (`pgrep -a -x zot` ne trouve rien) et le dossier du banc est effacé (`find … -delete`).

Verdict : **B4 tenue à sec.** Le script frère reprend `pousser` et les constantes de `entree-go.sh`, dans son propre dossier.
Il épingle `2dfbca42…` en citant `entree-go-publier.log`, et ne lit rien sous `07d/`. B4 ne référence rien : il se place dès que Zot est en service, et
avant B5b.
