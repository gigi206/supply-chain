# Brique 15, J1 : prédictions (écrites avant la question)

Écrites le 04/12/2026 (2026-12-04T14:59:28Z), avant toute question sur J1 et avant le script. J1 n'est pas accordé. Le script, sur le modèle de [`j1-releve.sh`](../../13b-ort-scancode/j1-releve.sh) de la 13b, sera écrit après l'accord et commité avant le passage.

## Ce que J1 ferait, s'il est accordé

Un relevé à distance, en lecture seule, vers deux hôtes : `api.securityscorecards.dev` et `api.github.com`. Rien n'est installé ni exécuté depuis l'extérieur. Seuls des textes de réponse d'API sont lus.

- `gh` part sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire. curl part sans `-L`.
- Les réponses brutes restent sous `~/.cache` (hors git).
- Les journaux ne contiennent aucun identifiant de personne : auteurs et fusionneurs sont comptés, pas nommés.

Candidats relevés d'office : **Ceph** (`ceph/ceph`, ligne 33 de [`projects.tsv`](../../../tools/health/projects.tsv)) et **SeaweedFS** (`seaweedfs/seaweedfs`, absent de `projects.tsv` ; verdict au doc 04, ligne 135, sans ligne de mesure au tableau). Les candidats sans entrée au doc 04 ne sont relevés que si le propriétaire les choisit. Un candidat hébergé hors de GitHub fera l'objet d'une question à part.

## Prédictions

| N° | Prédiction | Confiance | Où la lire |
|---|---|---|---|
| P1 | Ceph a publié une version dans les 6 derniers mois (critère du doc 04, §1) | haute | étape `ceph` |
| P2 | L'API Scorecard rend pour `ceph/ceph` un score inférieur à 6 (4,6 au 28/10) | moyenne | étape `ceph` |
| P3 | Ceph ne publie pas ses versions comme releases GitHub (paquets et images servis ailleurs) : la forme de distribution n'est pas lisible par ces deux hôtes | moyenne | étape `ceph` |
| P4 | La documentation de RGW, à la dernière étiquette, décrit S3 Object Lock avec les modes `GOVERNANCE` et `COMPLIANCE` | haute | étape `ceph` |
| P5 | Cette documentation ne dit pas qu'une rétention `COMPLIANCE` résiste à l'administrateur du cluster (outil `radosgw-admin`, accès direct aux pools) | basse | étape `ceph` |
| P6 | Ceph a un SECURITY.md à la racine ou sous `.github/` | basse | étape `ceph` |
| P7 | SeaweedFS a publié une version dans les 30 derniers jours | haute | étape `seaweedfs` |
| P8 | L'API Scorecard rend pour SeaweedFS un score inférieur à 6 | moyenne | étape `seaweedfs` |
| P9 | Sur 90 jours, le compte le plus actif de SeaweedFS porte plus de 80 % des commits (bus factor ~1 au doc 00, ligne 245) | haute | étape `seaweedfs` |
| P10 | Le code de SeaweedFS, à la dernière étiquette, traite les en-têtes Object Lock du S3 (rétention, mode `COMPLIANCE`) ; sa documentation (wiki) n'est pas lisible par `api.github.com` | basse | étape `seaweedfs` |
| P11 | Les releases de SeaweedFS portent des sommes, mais aucune signature ni attestation de provenance | basse | étape `seaweedfs` |

**P4, P5 et P10 comptent le plus.** *Lecture de la session* : P4 et P10 disent si le mode compliance existe chez les deux candidats. P5 dit ce que « suppression refusée » peut valoir sur un laptop où le propriétaire est root (point 1 du [README](../README.md)). Aucune ne tranche un point ouvert : elles le préparent.

## Ce que J1 ne mesure pas

- Aucune résistance réelle : rien n'est installé, aucune suppression n'est tentée.
- Les sites de distribution hors GitHub (paquets de Ceph, par exemple) : non lus, hôtes non accordés.
- Les candidats sans entrée au doc 04, sauf choix du propriétaire.
