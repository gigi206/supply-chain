# Brique 17, J8 : prédictions du relevé de la spec `runtime-trace`

Écrites le 04/12/2026 avant toute question sur J8 et avant le script. Ce dernier sera écrit après l'accord et commité avant le passage. Source des prédictions : le résumé de J1 ([`j1-intoto.log`](j1-intoto.log)), seule trace de la spec dans le dépôt ; le reste vient de la mémoire de la session et est marqué comme tel.

**Objet de J8** : lire, en lecture seule, `spec/predicates/runtime-trace.md` du dépôt `in-toto/attestation` au commit `50bf01716982`, celui de l'arbre lu par J1 (ligne 3), par `gh api`, sans GITHUB_TOKEN. Les requêtes partent sous le compte GitHub du propriétaire, avec les identifiants enregistrés de `gh`. Au journal : le sha256 du fichier, ses titres, les noms des champs avec leur numéro de ligne et les clés de l'exemple JSON, sans recopier le texte de la spec ; le journal passe par le masque d'adresses. Le fichier reste dans `~/.cache/supply-chain-poc/17/j8` jusqu'au convertisseur. Aucun autre hôte ; ni ssh, ni pod.

| N° | Prédiction | Source |
|---|---|---|
| P1 | Le commit `50bf01716982` se résout en un SHA complet unique, et c'est lui qui sert de référence à la lecture | J1, ligne 3 |
| P2 | Le fichier fait 342 lignes à ce commit | J1, ligne 22 (lu sur `main`, au même commit) |
| P3 | Type URI `https://in-toto.io/attestation/runtime-trace/v0.2`, version `0.2.0` | J1, lignes 24 et 25 |
| P4 | Aucune ligne ne contient `REQUIRED` | J1, ligne 43 |
| P5 | La ligne 241 porte `"type": "https://github.com/cilium/tetragon/v0.8.4"`, dans l'exemple | J1, ligne 53 |
| P6 | Les titres de niveau 1 à 3 sont les douze de J1, dans le même ordre, dont `### Fields` et `## Example` | J1, lignes 31 à 42 |
| P7 | *De mémoire, non lue, à infirmer* : le prédicat a pour champs de tête `monitor`, `monitoredProcess`, `monitorLog` et `metadata` ; `monitorLog` regroupe des listes `process`, `network` et `fileAccess` | mémoire de la session |
| P8 | *Non prédit* : le format de chaque événement de `monitorLog`, et le champ qui porte le sujet (outre `subject` de l'énoncé in-toto) | aucune source |
| P9 | Seul `api.github.com` est contacté ; aucun fichier n'est écrit dans le dépôt hors du journal `resultats/j8-spec.log` et de deux lignes de `resultats/chrono.tsv` | conception |

Un écart sur P1 à P6 voudrait dire que le dépôt a été réécrit ou que la lecture de J1 était fausse : il serait signalé, sans conclusion. Un écart sur P7 corrige la mémoire de la session, rien de plus.
