# Rejeu de zéro « go-amont », B13 : re-poussée de la VSA 5bca79d7, prédictions (2026-12-01T10:58:58Z)

À sec, dans la suite de B12, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte seul : ni cluster, ni
Zot. Aucune clé ni aucun mot de passe n'est lu, et rien n'est signé ni poussé. Le dossier
`~/.cache/supply-chain-poc/rejeu-go-amont/b13-banc` est effacé à la fin. Script :
[rejeu-go-amont-b13-banc.sh](rejeu-go-amont-b13-banc.sh). Journal : `rejeu-go-amont-b13-banc.log`, jamais réécrit.

## Pourquoi

Le protocole fait re-pousser par le rejeu la VSA `5bca79d7` de l'étape 9 de la 07d, sous `POUSSER_VSA=1` et avec un accord
nommé, sans la refaire. Ce n'est possible que si le manifeste reconstruit au moment du push est le même. Or
`rejeu-go-4.sh pousser_vsa` (l. 380 et suivantes) construit ce manifeste à partir de quatre éléments :
- le bundle archivé dans git (`e9-vsa.bundle.json`) ;
- une configuration vide ;
- deux types fixes ;
- le descripteur du sujet, le deb lu dans Zot.

Aucun champ ne dépend de la date. Si le deb redonne `17cc214b` (B10), le descripteur est le même, et le manifeste aussi.

`rejeu-go-4.sh` ne peut pas être appelé tel quel. Son journal `e9-pousser_vsa.log` existe déjà, et il refuse dans ce cas.
Ses étapes écrivent aussi sous `~/.cache/supply-chain-poc/07d/e9` par des chemins littéraux.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (3) | entrées | `rejeu-go-4.sh` égal à HEAD ; les trois fichiers archivés sans modification hors commit ; manifeste archivé = `5bca79d7` |
| M (4) | manifeste reconstruit | lignes `printf` contenues telles quelles ; sujet `17cc214b` ; reconstruit identique à l'octet au manifeste archivé ; digest `5bca79d7` |
| J (2) | appel tel quel | journal déjà présent ; chemins littéraux sous `07d/e9` présents |

Bilan prédit : 9 OK, 0 KO. Durée : une seconde.

## Critère

- 9 OK : la re-poussée de B13 redonnera `5bca79d7`, à condition que B10 redonne `17cc214b`. B13 = `etape_pousser_vsa` et
  `etape_lire_vsa`, extraites avec leurs fonctions d'appui, sous `POUSSER_VSA=1`. Deux substitutions sont nécessaires :
  - le chemin `~/.cache/supply-chain-poc/07d/e9` devient le dossier du script frère ;
  - le journal devient celui du script frère, et non `07d/resultats/e9-*.log`.

  `R` reste `07d/resultats` pour la lecture du bundle et de l'énoncé. La copie du manifeste qu'écrit `etape_pousser_vsa` dans
  `$R` est à rediriger, ou à vérifier identique.
- Un manifeste différent : la VSA ne serait pas re-poussable telle quelle, et il faudrait la refaire (rebuild, énoncé et
  signature, sur accord nommé).

Non couvert : le push lui-même (compte `poc-replay`), `lire_vsa`, et la validité d'une VSA datée du 30/11 pour la porte après
le rejeu (B14).

## Résultat (note de 2026-12-01T10:59:29Z)

Passage unique lancé à 10:59:17Z sur le dépôt `9c39d9e6`. Journal : [rejeu-go-amont-b13-banc.log](rejeu-go-amont-b13-banc.log).
Bilan : 9 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé.

- M : les trois lignes `printf` de `etape_pousser_vsa` reconstruisent le manifeste à l'octet près. Elles prennent le bundle de
  git (2 571 octets) et le sujet `17cc214b` (400 octets), et le digest obtenu est `5bca79d7`.
- J : l'appel tel quel est refusé, puisque le journal existe, et les deux étapes écrivent sous `07d/e9`.

Verdict : **B13 tenue à sec**, sous condition de B10. La VSA `5bca79d7` est re-poussable telle quelle si le deb redonne
`17cc214b`. B13 extrait `etape_pousser_vsa` et `etape_lire_vsa`, avec deux substitutions : le chemin `07d/e9` et le
journal. Le push garde son accord nommé (`POUSSER_VSA=1`).
