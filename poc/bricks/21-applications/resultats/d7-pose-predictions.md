# Étape D : liste revue posée dans le cluster, prédictions

Écrit le 2026-12-30T13:35:33Z, à sec. À cette heure, la pose n'était pas accordée. **Accord donné** : « Oui », verbatim, 2026-12-30T16:17:07Z, sur la question « Je mets aussi à jour la liste des tâches acceptées dans le cluster, avec ces trois ajouts et les quatre Jobs de contrôle, pendant la même séance ? », reprises après erreur comprises. Script : [`caddy-pose.sh`](../caddy-pose.sh), dérivé de [`u24-q-pose.sh`](../../16-matrice-complete/u24-q-pose.sh), joué le 28/12.

**Ce que la pose change** : la clé `taches.yml` de la ConfigMap `porte/porte`, et rien d'autre. Trois références de plus, aucune retirée (30 puis 33) :

| Référence | Tâche | Pour |
|---|---|---|
| `37f0d395` | `construire-image`, privilégiée sous Kata, sans réseau | caddy |
| `3883ee29` | `preparer-entrees` | caddy |
| `d55772f7` | `construire-image`, privilégiée sous Kata, sans réseau | `sample-app` en Go 1.26.12 (session « closure ») |

La porte les acceptera dans toute provenance, sans distinguer les applications.

**Si la liste du dépôt change encore** avant la pose, le script s'arrête : les trois références y sont écrites, et l'empreinte relevée par les témoins est exigée à la pose.

| Id | Mesure | Prédiction |
|---|---|---|
| Y-1, Y-2 | liste en service ; références ajoutées, retirées, total | `2a44a9dd` ; les trois, 0, 33 |
| Y-3 à Y-5 | Job 1, deb trixie en service, liste en service | admis, comme le 28/12 |
| Y-6, Y-7 | Job 2, caddy avec sa source déclarée, liste en service | refusé par `trusted_task.trusted` seul ; ni VSA ni scan |
| Y-8, Y-9 | patch | 33 références ; autres clés inchangées |
| Y-10 | Job 3, deb trixie, liste posée | comme le Job 1 ; sinon l'ancienne liste revient seule |
| Y-11 | Job 4, caddy, liste posée | aucune violation de ec, cinq règles `porte.*` réussies |
| Y-12 | Job 4, autres contrôles | horodatage admis ; **VSA et scan refusés**, donc Job en échec |
| Y-13 | Grafana | Events des Jobs et audit du patch présents |

**Résultats** ([témoins](caddy-pose-temoin.log), [pose](caddy-pose-pose.log), [Grafana](caddy-pose-grafana.log)) : liste posée le 2026-12-30T16:44:02Z, relue à `298a3dac`, 33 références. **Y-1 à Y-13 tenus, 0 écart.** Le deb en service est jugé pareil avant et après. Caddy passe de « refusé par `trusted_task.trusted` » à aucune violation de ec ; la porte le refuse encore, faute de VSA et de scan. Le scan du Job 1, laissé ouvert par la prédiction, est admis.

**Réserve sur Y-13** : le compte des Events (72) est le même que celui lu pour `c2-caddy-2`, avec un autre filtre. Coïncidence possible, non vérifiée : aucun filtre témoin, qui devrait rendre 0, n'a été joué. **Fait le 30/12 à 2026-12-30T22:34:32Z** ([journal](caddy-scan-cluster-grafana.log)) : 36 lignes pour les Jobs de la pose, 0 pour une chaîne absente ; le filtre distingue donc bien. L'égalité des deux 72 reste inexpliquée. Demande d'origine : au prochain allumage.

**Confiance** : haute pour Y-1 à Y-5 et Y-8 à Y-10, déjà vus le 28/12. Moyenne pour Y-6, Y-7, Y-11 et Y-12 : ce serait la première fois que la vraie porte juge caddy, les règles n'ayant été jouées que sur l'hôte.

**Répétition sans cluster** : [`caddy-pose-banc.sh`](../caddy-pose-banc.sh), faux `kubectl`, journaux réels de la pose de Debian 12. **Bilan prédit** : 16 contrôles conformes. **Résultat** ([journal](caddy-pose-banc.log), 2026-12-30T13:35:38Z) : 17 conformes, 0 écart ; le compte prédit était faux d'un. La ligne « KO journal existant » du journal vient du second lancement, refusé exprès (R-2). **Passage 2** (retouche demandée par le conseiller : le retour à la main ne dépend plus de la déclaration) : 19 contrôles conformes prédits. [Résultat](caddy-pose-banc-passage2.log) : 18 conformes, 1 écart (R-16), dû au banc : il relançait le témoin dans un cas déjà joué, et le script refusait pour son journal existant. **Passage 3**, cas neuf pour R-16 : 19 conformes prédits. [Résultat](caddy-pose-banc-passage3.log) (2026-12-30T13:40:06Z) : 19 sur 19. Elle ne prouve ni les droits, ni le Job réel, ni Zot, ni Loki.

**Place dans la suite** : la pose peut se faire dans la même séance que la reconstruction ([déroulé](d6-reconstruction-predictions.md)), après elle. Elle ne demande ni OpenBao, ni la construction : si celle-ci s'arrête faute de place, la pose reste jouable.
