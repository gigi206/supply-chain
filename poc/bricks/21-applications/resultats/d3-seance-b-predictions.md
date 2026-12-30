# Étape D, séance B : rejeu compté de caddy, déroulé et prédictions

Écrit le 2026-12-30T09:20:19Z, avant tout lancement. Chaque passage attend l'accord du propriétaire. Pas avant le **2026-12-30T22:45:02Z** (fin de la construction + 24 h) ; le script refuse avant.

**Modifié le 30/12, avant tout lancement** : le propriétaire a accordé la séance (« Oui », 2026-12-30T19:53:20Z), puis levé le délai de 24 h (« Ne tiens pas compte du délai de 24h », verbatim, 2026-12-30T21:46:19Z, puis « 2 », 2026-12-30T21:46:57Z, « Lever le délai et pousser »). La séance peut commencer après la poussée de la politique modifiée. Changent : la politique (section 3), une condition de `vsa.py` (`timeVerified` postérieur à `finishedOn`, écart affiché) et la garde de `rejeu-caddy.sh`. Les prédictions DB-1 à DB-5 ne changent pas ; l'écart attendu dans DB-4 est d'environ 23 h.

**Conditions de départ**

- Pour le rejeu : aucune autre. La copie vérifiée de la séance A est restée dans la VM (`/home/replay/caddyrv/r3`) ; Zot et Forgejo ne servent pas.
- Pour la signature de la VSA : politique validée par le propriétaire, sans mention de projet, enregistrée et poussée, et **dernier commit local poussé**. Donc aucun commit entre cette poussée et l'étape `vsa`.

| Ordre | Étape | Effet | Attendu |
|---|---|---|---|
| 1 | `caddy-rv-domaine.sh demarrer-b` | Allume `sc-replay` seule | DB-1 : ssh répond, seuils tenus |
| 2 | `rejeu-caddy.sh rebuild`, avec `ATTENTE_HORS_LIGNE=600` | Efface la répétition dans la VM, relit la place, coupe le lien réseau de la VM, reconstruit, rétablit le lien après 600 s | DB-2 : environ 10 900 Mo libres après l'effacement. DB-3 : image `df740531`, verdict PASSED, second moteur `dbc6eaec`, sortie de la VM inchangée pendant la coupure, fin avant le rétablissement |
| 3 | `rejeu-caddy.sh vsa` | Écrit l'énoncé et le **signe** avec la clé du domaine, dans la VM ; rien n'est publié | DB-4 : aucun KO, signature vérifiée, énoncé et bundle copiés dans `resultats/` |
| 4 | `caddy-rv-domaine.sh arreter-b` | Éteint la VM | DB-5 : éteinte, sans arrêt forcé |

**Pourquoi 600 s et non 1 200** : la répétition a duré 146 s, plus 20 s d'attente au départ. 600 s laissent plus de trois fois cette durée. Si la reconstruction dépasse, le script rend un KO et rien n'est signé.

**Après la reconstruction du 30/12** (`c2-caddy-2`, quatre attestations au lieu de deux) : la séance B repart de la copie restée dans la VM, qui en a deux. Au cas où un nouveau transport serait nécessaire, les contrôles du rejeu sont rejoués sur l'hôte avec les quatre (`CONSTRUCTION=2 PASSAGE=4`, étape `entrees` du [banc](../caddy-rejeu-banc.sh)). Prédit : 16 conformes, 4 énoncés sur 4 lus, provenance de `c2-caddy-1` retenue. [Résultat](caddy-rejeu-banc-entrees-passage4.log) : tenu, 16 sur 16 ; 4 énoncés sur 4 (signatures simulées, comme aux passages précédents ; compte lu dans le journal du contrôle, non gardé). La VSA citera donc `c2-caddy-1`, construite **avant** la déclaration, pour la même image.

**Hors de cette séance** : publication de la VSA dans Zot, scan, inscription des tâches, porte réelle.

**Confiance** : haute pour DB-1, DB-3 et DB-5 ; moyenne pour DB-2 (déduite des tailles de la séance A) et DB-4 (`vsa.py` n'a jamais rendu d'accord avec les vraies signatures de caddy).

**Reprises prévues** : corriger un script non signé et rejouer l'étape, sur le même périmètre. Pour `vsa.py` ou `rebuild.sh`, une correction demande une nouvelle poussée avant de signer : autre question.

## Résultats (séance du 2026-12-30T21:50:09Z au 2026-12-30T22:00:51Z)

| Prédiction | Résultat |
|---|---|
| DB-1 | **Tenue** : ssh en 11 s, seuils tenus ([journal](caddy-rv-demarrer-b.log)) |
| DB-2 | **Tenue** : 10 873 Mo libres ([journal](caddy-rv-rebuild.log)) |
| DB-3 | **Tenue** : `df740531`, PASSED, second moteur `dbc6eaec`, aucun octet émis pendant la coupure, fin à 21:53:26Z pour un rétablissement à 22:00:29Z |
| DB-4 | **Tenue** : aucun KO, signature vérifiée, écart de 23:07:34 ([journal](caddy-rv-vsa.log)) |
| DB-5 | **Tenue** : éteinte en 4 s, sans arrêt forcé ([journal](caddy-rv-arreter-b.log)) |

Aucune reprise. Politique citée par la VSA : commit `491ac2f3`, sha256 `c24e1505…`. Relecture du conseiller après ce commit et avant sa poussée.
