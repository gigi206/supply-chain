# Chantier d'auto-amorçage : hausse du disque de sc-stockage, lectures par Grafana

Préparé le 06/12/2026 après la réponse « **Grafana d'abord** » du propriétaire, 2026-12-06T17:20:52Z (heure lue dans le journal de la session). Suite du relevé de [`c3-predictions.md`](c3-predictions.md) (section « Relevé complémentaire du disque ») : pente continue de 0,7335 à 0,7486 en 17 h 45 min, cause non lue. **Lectures seules**, par l'API de requêtes de Grafana (`/api/ds/query`), compte auditeur, source Prometheus. Ni ssh, ni cluster, ni Loki, ni écriture.

## Lectures faites avant l'écriture (dépôt seul ; le dépôt n'est pas l'état en service)

- **Taille** : 30 Go de disque virtuel (`08-trust-plane/vm.sh`, ligne 25, cité par le README de la 14, ligne 34). La hausse de 0,0151 vaut donc **environ 0,45 Go en 17 h 45 min**, soit environ 0,6 Go par jour (le système de fichiers est un peu plus petit que le disque : ordre de grandeur, pas mesure).
- **Ce qui écrit sur sc-stockage** : Zot, Forgejo, Prometheus (`/var/lib/prometheus`, `--storage.tsdb.retention.time=15d`), Loki (`/var/lib/loki`, `retention_period: 720h`), Grafana, Alertmanager, journald.
- **Ce que Prometheus collecte** (`19-observabilite/config/prometheus.yml`) : `prometheus` (lui-même), `alertmanager`, `alloy`, `kyverno`, `chains`, `openbao`, `zot`, `forgejo`, `fichiers` (dont `disque.prom`, un `df` de `/` et `/var/lib`). **Loki n'est pas collecté** : aucune métrique ne donne la taille de `/var/lib/loki`.
- **Dimensionnement de la 19b** (README de la 19b, lignes 91 et 92) : environ 59 Mo/h de journaux avant compression, 1,4 Go par jour, 4 à 9 Go en 30 jours après compression (hypothèse de ×5 à ×10). Le rejeu de zéro du 01/12 a remis Loki à vide : avec une rétention de 30 jours, Loki **remplit** sans encore rien effacer.

## Hypothèses (non mesurées)

- **H1, Loki** : remplissage depuis le 01/12, jusqu'à 30 jours. Ordre de grandeur compatible : 1,4 Go par jour divisé par 5 à 10 donne 0,14 à 0,28 Go par jour, sous les 0,6 Go relevés. H1 seule n'expliquerait donc pas tout.
- **H2, Prometheus** : remplissage jusqu'à 15 jours, si ses données ont aussi été remises à vide le 01/12 (non lu).
- **H3, Zot** : les écritures des sessions (C1 à C3 n'ont ajouté que des Ko ; les autres sessions, non lues).
- **H4, base Grype** (lue après la relecture du conseiller, après `85f8fe51`) : le minuteur `07a-sbom-grype/systemd/base-grype.timer` pousse chaque jour à 08:00 UTC (`RandomizedDelaySec=15min`) la base du jour dans `vulndb/grype:<date>` (`base-grype.sh`, ligne 3). `zot.json` garde les **11** étiquettes les plus récentes de `vulndb/grype` (`mostRecentlyPushedCount`, lignes 14 à 24), avec un délai de 336 h. Depuis le rejeu du 01/12, moins de 11 bases sont gardées : Zot **grossit d'une base par jour** sans en effacer. La plus forte marche de la courbe (+0,0042, environ 0,13 Go, de 08:00Z à 08:15Z le 06/12) tombe dans cette fenêtre. C'est une piste, pas une conclusion.
- Les reculs ponctuels de la courbe vont avec une compaction (blocs de Prometheus toutes les 2 h, compacteur de Loki) ou la collecte de Zot (24 h).

## Lectures prévues (script écrit après le commit de ce fichier)

Retouchées après la relecture du conseiller (après `85f8fe51`). Toutes par `/api/ds/query`, source Prometheus, compte auditeur ; corps des réponses jamais affichés en entier : seules des valeurs numériques et des noms de métriques entrent au journal.

| N° | Requête | Forme |
|---|---|---|
| L0 | inventaire des noms : `count by (__name__, job) ({job=~"zot\|alloy\|prometheus", __name__=~".*(bytes\|size).*"})` (élargi après `85f8fe51` : les noms de L3 et L4 sont supposés) ; « illisible » si le nom n'est pas rendu | instantanée |
| L1 | `disque_utilise_ratio`, du 21/11 à maintenant (limite des 15 jours), pas d'1 h | plage |
| L2 | `prometheus_tsdb_storage_blocks_bytes + prometheus_tsdb_wal_storage_size_bytes`, même plage | plage |
| L3 | `sum(zot_repo_storage_bytes)`, même plage, lancée sans condition (0 point si absente) | plage |
| L4 | `sum(increase(loki_write_sent_bytes_total[1h]))` (octets envoyés à Loki par Alloy, par heure), même plage, sans condition. **C'est un débit** : le chiffre à comparer à 0,45 Go est la somme des points du repère au dernier, avec la moyenne par heure | plage |
| L5 | les cinq dépôts de Zot qui ont le plus grossi depuis le repère : `topk(5, zot_repo_storage_bytes - zot_repo_storage_bytes offset <secondes depuis le repère>)` ; la seule lecture qui nomme quelque chose. Limite : avec la déduplication des blobs, la somme par dépôt peut surcompter | instantanée |

Pour chaque série : premier point disponible, valeur au 05/12 23:00Z et à la dernière heure, écart en octets (ou en ratio pour L1), et la hausse par jour depuis le premier point.

## Prédictions

- **D1** L0 : `disque_utilise_ratio` et les deux métriques `prometheus_tsdb_*` présentes (confiance haute) ; `zot_repo_storage_bytes` présente (moyenne : dépend des extensions de Zot) ; `loki_write_sent_bytes_total` présente sous le job `alloy` (moyenne : nom du composant `loki.write`).
- **D2** L1 : premier point **au plus tôt le 01/12** si le rejeu a remis Prometheus à vide (non prédit : les deux sont possibles) ; pente positive sur toute la plage depuis le 01/12, sans marche de plus de 0,02 hors des écritures connues (rejeu, briques 14, 15, 17).
- **D3** L2 : Prometheus grossit, mais de **moins de 0,1 Go** sur les 17 h 45 min (confiance moyenne : quelques milliers de séries).
- **D4** L3 : Zot varie de **moins de 0,1 Go** sur la même fenêtre (confiance moyenne : aucune écriture connue de cette session hors bundles de quelques Ko).
- **D5** L4 : de l'ordre de **10 à 60 Mo par heure** envoyés à Loki (confiance basse : la 19b mesurait 59 Mo/h avant compression, et `sent_bytes` compte des données déjà encodées).
- **D7** L5 (si la métrique existe) : `vulndb/grype` parmi les dépôts qui ont le plus grossi (confiance moyenne) ; L3 montre une marche le 06/12 entre 08:00Z et 09:00Z.
- **D6** Conclusion attendue : la hausse se répartit sans que L2 et L3 l'expliquent ; **Loki reste la cause la plus probable, par élimination, sans être nommé** (aucune métrique de sa taille sur disque). Si L2 ou L3 expliquent plus de la moitié de 0,45 Go, l'hypothèse change.

## Limites écrites d'avance

- Ces lectures peuvent **ne pas nommer la cause** : seul un `du` sur la VM le ferait (option 2, accord nommé).
- La taille en octets vient d'un ordre de grandeur (disque virtuel de 30 Go), pas d'une mesure du système de fichiers.

## Accord

Option « Grafana d'abord », choisie par le propriétaire le 06/12 : lectures L0 à L4 ci-dessus, compte auditeur, source Prometheus seule.

## Résultats (passage du 06/12, de 17:25:33Z à 17:25:34Z, journal [`disque-lectures.log`](disque-lectures.log))

Un seul passage, après la relecture du conseiller et les retouches (`981aaf18`). Source Prometheus seule, compte auditeur.

| N° | Mesure | Prédiction | Verdict |
|---|---|---|---|
| D1 | les quatre métriques visées existent (`disque_utilise_ratio`, `prometheus_tsdb_*`, `zot_repo_storage_bytes`, `loki_write_sent_bytes_total`) | présentes | tenue |
| D2 | premier point le 01/12 à 17:00Z (Prometheus remis à vide par le rejeu) ; 0,3391 ce jour-là, 0,7496 le 06/12 à 17:00Z ; **marche de +0,1786 (environ 5,4 Go) le 04/12 de 20:00Z à 21:00Z** | pas de marche de plus de 0,02 hors des écritures connues | **écart** : cette marche n'est rattachée à aucune écriture lue |
| D3 | Prometheus : +0,004 Go depuis le repère (0,073 Go en tout) | moins de 0,1 Go | tenue |
| D4 | Zot (somme par dépôt) : +0,217 Go depuis le repère (8,559 Go en tout) | moins de 0,1 Go | **écart** : la base Grype (H4) n'était pas dans la prédiction |
| D5 | Loki : 1,970 Go envoyés par Alloy depuis le repère (19 heures, 103,7 Mo par heure ; 72,4 Mo par heure sur toute la plage) | 10 à 60 Mo par heure | **écart** : débit plus haut que prévu |
| D7 | L5 : `vulndb/grype` +0,216 Go, en tête ; les autres dépôts à 0 Go | `vulndb/grype` en tête | tenue (la marche horaire de L3 n'a pas été lue) |
| D6 | répartition sur les 18 h depuis le repère : disque +0,0161 (environ 0,48 Go sur 30 Go) ; Zot 0,217 Go (environ 45 %) ; Prometheus 0,004 Go ; **reste environ 0,26 Go, non mesuré** | Loki cause la plus probable par élimination, sans être nommé | tenue en partie : la base Grype est **nommée** pour environ 45 % ; Loki reste la cause probable du reste, **par élimination seulement** |

**Ce que cela dit** :
- **Base Grype** : une base par jour (environ 0,2 Go) s'ajoute dans `vulndb/grype`. `zot.json` en garde 11 : la croissance de ce dépôt s'arrête quand 11 bases sont gardées, vers le 11/12 si une base a été poussée chaque jour depuis le 01/12 (non lu).
- **Loki** : 72 à 104 Mo par heure envoyés, rétention de 30 jours, rien n'est effacé avant le 31/12. Sa taille sur disque n'est pas mesurée : aucune métrique ne la donne.
- **Marge** : 0,0504 sous l'alerte à 0,8 au dernier point, soit environ 1,5 Go sur un disque de 30 Go. Au rythme des 18 dernières heures (environ 0,48 Go), cela fait environ trois jours. **C'est une extrapolation, pas une mesure** : la base Grype s'arrêtera, et le débit de Loki varie.
- **Non expliqué** : la marche du 04/12 de 20:00Z à 21:00Z (+0,1786) et celle du 04/12 au 05/12 (0,4528 puis 0,6817 au premier point de chaque jour).
- **Limites** : la somme par dépôt de Zot peut surcompter (déduplication) ; la taille en octets du disque est un ordre de grandeur ; seul un `du` sur la VM nommerait Loki et la marche du 04/12.

Ces lectures entrent dans le cumul du chantier (voir [`estimation.md`](estimation.md)).
