# Brique 11, J1 : prédictions (écrites avant le passage)

Accord : « Lance J1 », réponse du propriétaire à 2026-12-03T13:23:34Z, sur la question « Je lance J1, le relevé à distance en lecture seule ? ». Hôtes autorisés : `api.securityscorecards.dev`, `api.github.com`, `codeberg.org`. Rien d'installé ni d'exécuté depuis l'extérieur : seuls des textes de réponse d'API sont lus.

Les journaux ne contiennent aucun identifiant de personne : les auteurs et les fusionneurs sont comptés, pas nommés.

| # | Prédiction | Ce qui la tranche |
|---|---|---|
| P1 | ko (`ko-build/ko`) a publié au moins une release dans les 12 derniers mois, et sa dernière release porte un fichier de sommes et au moins une pièce de signature ou de provenance (`.sig`, `.pem`, `.intoto.jsonl`, bundle) | `j1-ko.log` |
| P2 | L'API Scorecard rend un score pour ko (pas « n/d ») | `j1-ko.log` |
| P3 | StageX a publié une étiquette de release postérieure à sx2026.09.0 | `j1-stagex.log` |
| P4 | StageX contient un paquet Go | `j1-stagex.log` |
| P5 | Les `.ko.yaml` de Tekton aux trois tags en service fixent une image de base, épinglée par digest | `j1-recettes.log` |
| P6 | Les `go.mod` des cinq dépôts aux tags en service demandent Go 1.24 ou plus | `j1-recettes.log` |
| P7 | Zot v2.1.22 se construit par un Dockerfile multi-étapes, depuis une image Go | `j1-recettes.log` |

## Résultats (passage du 03/12/2026, 13:24:44Z à 13:28:42Z)

| # | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue** | v0.19.1 du 29/06/2026, 3 releases en un an ; `checksums.txt` et `multiple.intoto.jsonl` ; ni `.sig`, ni `.pem`, ni bundle |
| P2 | **Fausse** | Scorecard « n/d » pour `ko-build/ko` |
| P3 | **Tenue** | Trois étiquettes après 2026.09.0 : 2026.10.0, 2026.11.0 et 2026.11.1. Les étiquettes s'écrivent `AAAA.MM.N` : le filtre du passage 1, sur `sx`, n'en trouvait aucune (`j1-stagex-passage1.log`) |
| P4 | **Tenue** | `packages/core/go` à 2026.11.1 : `version = "1.27.4"`, avec deux autres lignes de version, 1.4 et 1.19.11 (lues comme une chaîne d'amorçage, non vérifié) |
| P5 | **Fausse pour Pipelines** | Chains et Triggers : `static-base@sha256:e150c890…`. Pipelines : même base par défaut, mais `entrypoint`, `nop` et `workingdirinit` sur `combined-base-image:latest`, une étiquette mobile, et `resolvers` sur `tini-git@sha256:2c18f0b3…` |
| P6 | **Tenue** | Directive `go` : Pipelines v1.15.5 **1.27.3**, Zot v2.1.22 **1.27.0**, Chains et Triggers 1.26.10, conforma/cli 1.26.7 ; aucune directive `toolchain` |
| P7 | **Tenue, avec un écart** | `build/Dockerfile` multi-étapes : `ghcr.io/project-zot/golang:1.27`, étiquette sans digest, puis `$BASE_IMAGE` |
