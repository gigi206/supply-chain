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

## Résultats (« Lance J1 (Recommandé) », 2026-12-04T15:15:39Z ; passage de 15:16:58Z à 15:19:02Z, code 0)

Journaux : [`j1-ceph.log`](j1-ceph.log), [`j1-seaweedfs.log`](j1-seaweedfs.log), par [`j1-releve.sh`](../j1-releve.sh), commité avant le passage (`732a9c8b`). D'un trait, sans reprise. Prédictions inchangées depuis `21d3ce9e`.

| N° | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue, par les dates de commit** | Aucune release GitHub ; 280 étiquettes `vX.Y.Z`. Dates du commit étiqueté : `v20.2.5` le 27/10/2026, `v21.2.0` le 26/10/2026, `v22.0.0` le 28/10/2026. La date de publication d'une version n'est pas lue. *Lecture de la session, non vérifiée* : chez Ceph, `X.0.z` et `X.1.z` seraient des étiquettes de développement, et `X.2.z` des versions stables |
| P2 | **Tenue** | Scorecard 4,7 (relevé du 30/11 ; Maintained 10, Signed-Releases -1, Code-Review 10) |
| P3 | **Tenue** | 0 release GitHub depuis un an ; `releases/latest` en 404. La forme de distribution n'est pas lisible par ces deux hôtes |
| P4 | **Tenue** | À `v22.0.0` (commit `90b50e9b8799`), `doc/radosgw/s3/objectops.rst`, ligne 491 : mode de rétention « GOVERNANCE/COMPLIANCE » ; `bucketops.rst`, lignes 408 à 433 : configuration Object Lock du bucket. 69 pages lues, 9 citent le motif |
| P5 | **Tenue à la lettre du motif, sans valeur** | Aucune ligne lue ne dit qu'une rétention `COMPLIANCE` résiste à l'administrateur ; seul `bypass-gc` sort pour `bypass`. Mais le motif ne cherchait pas `radosgw-admin`, et les pages d'administration n'ont pas été lues pour ce point : la question reste entière |
| P6 | **Tenue** | `SECURITY.md` à la racine ; 10 avis publiés, dont 7 depuis un an |
| P7 | **Tenue** | SeaweedFS 4.56 du 30/11/2026 ; 51 releases en un an, aucune préversion ; 25 stables depuis 6 mois |
| P8 | **Fausse** | Scorecard « n/d » : l'API ne rend aucun score |
| P9 | **Fausse** | Compte humain le plus actif : 4 119 commits sur 5 665 en 90 jours, **73 %**, sous les 80 % prédits. Mais **2 comptes de fusion** sur les 100 dernières PR, **le premier à 99** |
| P10 | **Tenue pour le code, non mesurée pour le wiki** | À 4.56 (commit `604d39101239`), `weed/s3api/s3api_object_retention.go`, ligne 32 : erreur « object is under COMPLIANCE mode retention and cannot be deleted or modified » ; 8 fichiers lus, 4 citent le motif. Le dépôt a un wiki (`has_wiki` vrai) ; qu'il soit illisible par `api.github.com` n'est pas mesuré |
| P11 | **Tenue** | 87 pièces, dont 43 sommes **MD5** (`.md5`) ; aucune signature, attestation ni SBOM |

**Santé, comptée (aucun nom)** :
- Ceph : 3 950 commits en 90 jours, 183 comptes humains, le plus actif à 6 % ; 23 comptes de fusion sur les 100 dernières PR, le premier à 31 ; licence `NOASSERTION` pour l'API GitHub.
- SeaweedFS : 5 882 commits en 90 jours (5 665 humains), 130 comptes humains, le plus actif à 73 % ; 2 comptes de fusion, le premier à 99 sur 100 ; **57 avis publiés, tous depuis un an** ; licence Apache-2.0.

**Constats**
- *Écart du motif* : la recherche de la documentation de SeaweedFS par chemin (`lock`) a pris six pages `sw-block/design/…` (« b**lock** ») ; seule `test/s3/retention/README.md` concerne la rétention. Rien n'en est tiré.
- La documentation de Ceph est lue à l'étiquette la plus haute (`v22.0.0`), qui n'est peut-être pas une version stable (voir P1).
- Les verdicts du doc 04 ne changent pas ici. Les chiffres de SeaweedFS (99 fusions sur 100 par un compte, 57 avis en un an) et l'absence de signature de SeaweedFS (celle de Ceph n'est pas lisible ici : pas de release GitHub) sont remontés au propriétaire, sans proposition de verdict.
- Réponses brutes dans `~/.cache/supply-chain-poc/15/j1` (hors git).
