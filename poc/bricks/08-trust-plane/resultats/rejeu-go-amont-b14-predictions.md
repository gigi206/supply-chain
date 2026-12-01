# Rejeu de zéro « go-amont », B14 : variante de porte-go-9.sh juger, prédictions (2026-12-01T11:00:27Z)

À sec, dans la suite de B13, avant le relevé du scan planifié de 11:15Z. Un seul passage, sur l'hôte seul : ni cluster, ni
Zot. Le dossier `~/.cache/supply-chain-poc/rejeu-go-amont/b14-banc` est effacé à la fin. Script :
[rejeu-go-amont-b14-banc.sh](rejeu-go-amont-b14-banc.sh). Journal : `rejeu-go-amont-b14-banc.log`, jamais réécrit.

## Pourquoi

Le protocole fait juger le deb `17cc214b` par la porte avec une variante de `porte-go-9.sh` sans `60f25f5c`. L'étape `juger`
(l. 65 et suivantes) juge deux debs :
- le deb neuf, avec les contrôles J1 et J2 (ec, horodatage, règles du PoC, VSA, scan) ;
- le deb de la 06 `60f25f5c`, pour le témoin de non-régression J3.

(b) ne reconstruit plus `60f25f5c`. J3 serait donc un écart à coup sûr. La variante retire `DEB06` et le bloc J3, et garde
J0, J1 et J2. `porte-go-9.sh` n'est pas appelé tel quel : il écrit sous `07d/porte-go-9` et ajoute un journal numéroté dans
`07d/resultats`. Le script frère redirige `T` et le journal, comme pour B7 à B13.

B13 a laissé une question ouverte : la VSA `5bca79d7`, datée du 30/11, reste-t-elle admise après le rejeu ? La porte juge la
VSA avec `politique/porte/vsa.sh`. Le banc relit ce qu'il contrôle.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (2) | entrées | `porte-go-9.sh` égal à HEAD ; une seule ligne hors commentaires cite `60f25f5c` (`DEB06`) |
| V (4) | variante | 6 lignes retirées, 0 ajoutée ; syntaxe valide ; plus de `DEB06`, de J3 ni de `60f25f5c` hors commentaires ; 7 contrôles J1 et J2 gardés |
| P (2) | `vsa.sh` | aucun contrôle de date ; critères : `predicateType`, `sujet`, `verifier.id`, `verificationResult` |

Bilan prédit : 8 OK, 0 KO. Durée : une seconde.

## Critère

- 8 OK : la forme de B14 est tenue à sec. B14 = variante de `juger`, après J6 (ConfigMap `porte`, liste revue après D2),
  B12 (scan) et B13 (VSA). La VSA du 30/11 reste recevable, car la porte ne juge pas sa date.
- P1 non nul : la porte contrôle une date, et la VSA du 30/11 pourrait être refusée après le rejeu. Il faudrait alors la
  refaire, sur accord.

Non couvert : le Job de la porte lui-même, la ConfigMap posée par le rejeu et la fraîcheur du scan (posée par B12).

## Résultat (note de 2026-12-01T11:00:56Z)

Passage unique lancé à 11:00:45Z sur le dépôt `113606d0`. Journal : [rejeu-go-amont-b14-banc.log](rejeu-go-amont-b14-banc.log).
Bilan : 8 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé.

- V : la variante retire 6 lignes (`DEB06` et le bloc J3) et garde les 7 contrôles J1 et J2.
- P : `vsa.sh` ne contrôle aucune date. Il retient une VSA sur quatre critères : `predicateType`, sujet, `verifier.id` et
  `verificationResult`. La VSA `5bca79d7` du 30/11 reste donc recevable après le rejeu. La question laissée ouverte par B13
  est tranchée.

Verdict : **forme de B14 tenue à sec.** B14 = variante de `porte-go-9.sh juger` (`T` et journal redirigés), après J6, B12
et B13.
