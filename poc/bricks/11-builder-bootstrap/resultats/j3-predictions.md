# Brique 11, J3 : reproduire les 12 binaires officiels de Triggers v0.37.2 et Pipelines v1.15.5 (prédictions, écrites avant le passage)

Choix du propriétaire : « Triggers et Pipelines », réponse reçue à 2026-12-03T15:22:13Z à la question « Quelle suite pour la brique 11 ? ». L'option disait que deux clones depuis github.com demanderaient un accord : il est demandé à part.

Méthode : celle de J2, qui a reproduit Chains au bit près. Script : [`j3-tekton.sh`](../j3-tekton.sh).

## Étape `officiel` : faite avant l'accord (hôte seul, 15:23:17Z à 15:23:24Z)

Journal : [`j3-officiel.log`](j3-officiel.log). Douze manifestes et leurs couches sont lus dans le cache OCI local du miroir de la 08, tous conformes à leur digest. Un binaire `/ko-app/*` est extrait par image. Les buildinfo sont gardés sous `~/.cache/supply-chain-poc/11/j3`.

- **Pipelines** (8 binaires) : go1.27.3, `vcs.revision=7c7d6de97aae…`.
- **Triggers** (4 binaires) : go1.27.1, `vcs.revision=799a5fbb9c58…`, `DefaultGODEBUG` déduit par Go.
- **Les 12** : `-trimpath=true`, `CGO_ENABLED=0`, `GOAMD64=v1`, **`vcs.modified=false`**, **aucun `-ldflags`**, modules embarqués (aucune somme `h1:`, inventaire).

## Ce que le passage touchera

| Étape | Touche | Accord |
|---|---|---|
| `sources` | **Réseau** : `git clone --depth 1 --single-branch --branch <étiquette>` de `https://github.com/tektoncd/triggers.git` (v0.37.2) et `https://github.com/tektoncd/pipeline.git` (v1.15.5), sous `~/.cache/supply-chain-poc/11/j3`. Taille non connue d'avance, modules embarqués compris ; elle sera relevée | **nommé, à demander** |
| `construire` | Hôte seul, hors réseau (`unshare --net`) : go1.27.3 et go1.27.1, déjà locaux | compris dans le même accord |
| `comparer` | Hôte seul | idem |

## Prédictions

| # | Prédiction |
|---|---|
| R1 | Les deux clones aboutissent. Leur tête est égale au commit de l'étiquette relevé en J1 (`799a5fbb9c58`, `7c7d6de97aae`) et au `vcs.revision` complet des binaires officiels. Arbres propres |
| R2 | Les 12 constructions aboutissent hors réseau, sans réglage « NON APPLIQUÉ » |
| R3 | **Les 12 binaires reconstruits sont identiques au bit près à l'officiel**, buildinfo complets égaux (confiance moyenne à haute, au vu de Chains) |
| R4 | Risque connu : un clone de **profondeur 1**. Si la version inscrite (`mod`) ou `vcs.time` diffère alors que le reste est égal, premier suspect : la profondeur du clone. Le remède est un clone complet, avec un nouvel accord |
