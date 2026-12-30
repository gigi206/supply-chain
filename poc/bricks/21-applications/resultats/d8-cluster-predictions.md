# Étape D, séance dans le cluster : publication de la VSA, scan, porte réelle et test négatif

Écrit le 2026-12-30T22:03:06Z, avant toute répétition et tout lancement. Chaque écriture attend l'accord du propriétaire.

**But** : faire juger caddy par la vraie porte avec tous ses contrôles (seuil, point 1), puis vérifier qu'elle le refuse pour une autre source que la déclarée (seuil, point 2).

**Choix fait pour le scan** : la ConfigMap `scan-config` sert à tous les scans planifiés. Elle n'est pas modifiée. Le job de caddy a la sienne, `scan-config-caddy-1` : même contenu, avec le [correctif](../correctifs/scanner-version.patch) qui refuse une application sans version lisible. Le correctif reste donc propre à caddy, et le scan est **unique** : la porte l'accepte 7 jours.

## À sec, sur l'hôte

| Prédiction | Attendu |
|---|---|
| Z-1, **tenue** ([journal](caddy-scan-rendre-passage2.log)) | `caddy-scan.sh rendre`, passage 2 : tout OK, 3 lignes changées au rendu, 6 ajoutées à `scanner.sh` |
| Z-2, **tenue** aux passages [2](caddy-scan-cluster-sec-passage2.log) et [3](caddy-scan-cluster-sec-passage3.log), puis [4](caddy-scan-cluster-sec.log) après les corrections ci-dessous ; le [passage 1](caddy-scan-cluster-sec-passage1.log) s'est arrêté sur un défaut du script (tri des journaux) | `caddy-scan-cluster.sh sec` : tout OK ; les règles de la porte admettent un prédicat récent sans KEV, et refusent une KEV, une base trop ancienne et un autre sujet |

## Dans le cluster

| Ordre | Étape | Effet | Attendu |
|---|---|---|---|
| 1 | `caddy-plateforme.sh vm-demarrer`, `alloy`, `reprise` (passage 4) | Trois VM allumées, Alloy relancé, OpenBao descellé, pods de la TSA et de Chains recréés, témoin, un passage d'horodatage | W-1 : comme au passage 3 |
| 2 | `rejeu-caddy.sh pousser_vsa`, puis `lire_vsa` | **Publie** la VSA dans `builds/vsa/caddy` de Zot | W-2 : tout OK ; relue en anonyme avec la clé du domaine, refusée avec celle de Chains ; dépôt de l'image inchangé |
| 3 | `caddy-scan-cluster.sh lancer`, puis `verifier` | Une ConfigMap et un Job dans `scan` ; **signe** avec la clé du scanner, par OpenBao, et **publie** l'attestation de scan dans `builds/scan/caddy` | W-3 : job réussi en moins de 10 min, version `v2.11.9` trouvée. W-4 : avis nombreux, 0 KEV, 0 paquet malveillant, aucun refus des règles de la porte. W-5 : `scan-config` inchangée |
| 4 | `caddy-porte-reelle.sh porte` | Un Job dans `porte` | W-6 : caddy **admis**, horodatage, VSA et scan bons |
| 5 | `caddy-porte-reelle.sh refus` | Deux Jobs dans `porte` | W-7 : refusé pour un autre dépôt, puis pour un autre commit, avec ce seul motif ; les autres contrôles restent bons |
| 6 | `caddy-scan-cluster.sh grafana`, `caddy-porte-reelle.sh grafana`, au moins 5 min après | Lectures par le compte auditeur | W-8 : au moins une ligne partout. W-9 : filtres témoins à 0, pour les lignes du job et pour les Events (réserve Y-13 de [d7](d7-pose-predictions.md)) |
| 7 | `caddy-plateforme.sh vm-arreter` (passage 4) | Trois VM éteintes | W-10 : sans arrêt forcé |

**Laissés après la séance** : la VSA et l'attestation de scan dans Zot, la ConfigMap `scan-config-caddy-1`, trois Jobs dans `porte`. Le Job de scan s'efface seul après une heure.

**Confiance** : haute pour W-1, W-2, W-5 et W-10 ; moyenne pour W-3 (premier scan de caddy, plus gros que `sample-app`), W-6 et W-7 (scripts jamais lancés) ; faible pour le compte de KEV de W-4, qui dépend de la base du jour. Une KEV ferait refuser caddy : ce serait un résultat, à traiter par une nouvelle décision. La base doit avoir 3 jours au plus ; sinon le scan est refusé par la porte.

**Place de `sc-build`** : cette séance ne construit rien. Le scan tourne sur `sc-confiance`. Le nœud des Jobs de la porte est à lire dans leur journal.

**Hors de cette séance** : la vérification 2 du choix 2 (source de caddy avec la recette de `sample-app`), qui demande une construction, donc de la place sur `sc-build`.

**Reprises prévues** : corriger un script non signé et rejouer l'étape, sur le même périmètre. Un objet resté d'un passage raté est gardé, et le suivant prend un autre nom (`PASSAGE=2` crée `scan-caddy-2` et `scan-config-caddy-2`).

## Corrections avant lancement (relecture du conseiller, après le commit `4bc5e3f8`)

- Lectures Grafana du job : trop d'échappements dans l'expression, qui aurait accepté n'importe quelle ligne. Réécrite sans échappement, contrôlée par `sec`, avec un filtre témoin.
- Reprise du scan : impossible en l'état, noms écrits en dur. Ils dépendent maintenant de `PASSAGE`.
- Masque des lignes sensibles : absent du journal, ajouté.

**Lu dans le code** : `poc-scan` peut écrire par digest sous `builds/scan/**` ; les alertes de scan et les KPI suivent une liste fermée (`sample-app` et ses paquets). Le scan de caddy ne lève donc aucune alerte et ne change aucun KPI. **Limite** : caddy n'apparaît pas non plus dans ces tableaux, et rien n'avertira quand son scan aura 7 jours.

**Seconde relecture du conseiller, avant tout lancement** (accord du propriétaire : « Oui », reçu avant 2026-12-30T22:14:28Z) :

- La relecture de l'attestation devient une étape à part, `verifier`, rejouable sans second scan. `lancer` la joue d'abord en témoin sur le dernier scan de `sample-app`, avant toute création.
- Arrêt avant création si la base Grype a plus de 71 h.
- Les sorties des phases d'authentification du job ne sont plus recopiées dans le journal : leur nombre de lignes seulement.
