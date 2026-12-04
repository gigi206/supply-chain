# Brique 17, voie 1 : prédictions de la conversion (événements de J9 vers `runtime-trace` v0.2)

Écrites le 04/12/2026, avant le premier passage du convertisseur [`trace_predicat.py`](../trace_predicat.py) et de son lanceur [`conversion.sh`](../conversion.sh), tous deux commités avant le passage. Travail local, sur l'hôte, sans réseau ni accord : entrées dans `~/.cache/supply-chain-poc/17/j9` (relevé de J9), sorties dans `resultats/`. Rien n'est signé.

**Valeurs proposées, à montrer au propriétaire dans la question de signature** (aucune n'est décidée) :
- `monitoredProcess.hostID` : `https://supply-chain.example/poc/sc-build/kata-essai` (aucune URI de plateforme n'existe pour le PoC ; domaine d'exemple du prédicat de scan de la 07a) ;
- `monitoredProcess.type` : `https://supply-chain.example/runtime-trace/essai/v1` (aucun `buildType` SLSA pour un pod d'essai) ;
- `monitoredProcess.event` : `urn:uuid:` suivi de l'UID du pod (relevé par J9).

**Comptes attendus**, déduits du témoin de J9 ([`j9-pod.sh`](../j9-pod.sh)) et des comptes du [journal de mesure](j9-mesure.log), pas des événements eux-mêmes :

| N° | Prédiction | Source |
|---|---|---|
| C1 | Le prédicat porte les sept champs requis (`monitor`, `monitor.type`, `monitoredProcess` et ses `hostID`, `type`, `event`, `monitorLog`), avec une liste `process` et une liste `network` non vides | J8 |
| C2 | Sur 52 événements vus, sont gardés ceux du seul conteneur témoin : 8 `date`, 6 `/bin/busybox` (echo A, nc A, echo B, tee, sha256sum, nc B), 1 `/bin/sh` (shell fils), et 0 à 4 `sleep` (boucle d'attente de la sentinelle, une seule fois tracée après l'agent prêt), soit **15 à 19 exécutions** et **2 connexions** | témoin ; 8 `date` et 6 `busybox` au journal |
| C3 | Parent gardé pour les 8 descendants du shell fils (4 `date`, echo B, tee, sha256sum, nc B) ; « non observé » pour les autres, dont le marqueur A, le nc A et l'exécution du shell fils | J9, S5 |
| C4 | `monitorLog.network` : deux entrées, `ip` 127.0.0.1, `port` 9, `protocol` `tcp` (minuscules), processus `/bin/busybox` | J9, S6 et S7 |
| C5 | `metadata` : début 2026-12-04T11:14:51Z, fin 2026-12-04T11:14:56Z ; l'extension de filtre compte 52 événements vus | J9, S10 |
| C6 | `monitor.configSource` : nom `j9-connect`, sha256 `6671bafd…` (celui du journal de mesure) | J9 |
| C7 | Deux passages donnent les mêmes octets | sortie triée |
| C8 | Le sujet archivé (`resultats/j9-sujet.txt`) a le sha256 `3c1d9f28…` du relevé de J9 | J9, S8 |
| C9 | `tools/secrets-depot.sh` ne trouve rien dans le prédicat ni dans le sujet | contenu anodin |

## Résultats (passage du 04/12/2026, 11:21:14Z, code 0)

C1 à C8 tenues au [journal](conversion.log) : 17 exécutions (dont 2 `sleep`), 2 connexions, 19 événements gardés sur 52, 8 parents gardés (tous `/bin/sh`, PID 248) et 9 « non observé », deux passages aux mêmes octets, sujet `3c1d9f28…`. C9 tenue : `tools/secrets-depot.sh` ne trouve rien (contrôle avant le commit des sorties).
