# Sonde : Kyverno comme juge de la porte, en mode JSON

**Demande du propriétaire (24/11/2026)** : « utiliser la dernière version de kyverno à la place de conforma ? ». Aucune décision n'est prise : la décision C (ADR 0000) reste ce qu'elle est, rien n'est modifié ailleurs.

**Question.** La réserve de la décision C tient à un fait : l'`ImageValidatingPolicy` ne donne à la politique qu'une provenance par type de prédicat, en 1.19.2 comme en 1.20.0 (lu). Si cosign vérifie les signatures et que Kyverno ne fait que **juger** un JSON qui contient **toutes** les provenances vérifiées (`ValidatingPolicy`, `evaluation.mode: JSON`), la réserve ne s'applique plus. Le CLI sait-il le faire, et **échoue-t-il fermé** ?

**Cadre.** Local, espace réseau vide (`unshare -rn`), sans cluster, sans registre, CLI 1.19.2 déjà installé (1.20.0 non installée : à rejouer sur accord). Provenances écrites à la main : la forme suit `porte_test.rego`, pas une vraie provenance de Chains. La vérification des signatures n'est pas dans la sonde.

## Prédictions (avant le premier passage)

- **S1** : le CLI évalue une `ValidatingPolicy` en mode JSON, avec `json.unmarshal` et `base64.decode`. Confiance moyenne (lu dans l'aide : `--json` ; fonctions utilisées en `ImageValidatingPolicy` dans `reserve-c`).
- **S2** : `integre` et `trois-provenances` sont admis ; `deux-moities`, `vide`, `sans-signature`, `autre-digest`, `autre-builder` et `builder-absent` sont refusés. Confiance moyenne.
- **S3** : un refus rend un code de sortie non nul. Confiance faible : un article lu dit le contraire pour `kyverno apply`.
- **S4** : `tache-illisible`, `objet-vide` et `enonces-absents` donnent une erreur d'évaluation, pas une admission. Confiance moyenne.
- **S5** : `json-invalide`, `fichier-vide` et `fichier-absent` donnent un code non nul. Confiance faible : le CLI ignore sans erreur un fichier `.json` passé comme ressource (banc Argo).
- **S6** : une politique cassée (CEL invalide) ou absente donne un code non nul. Confiance moyenne.
- **Règle** : si le code de sortie ne suffit pas, la porte devra exiger le bilan exact (`pass: 1` et tout le reste à 0). La sonde mesure les deux.

## Résultats (24/11/2026, 21:17:41 UTC, CLI 1.19.2, [`sonde-1.log`](resultats/sonde-1.log))

| Prédiction | Verdict |
|---|---|
| S1 | Tenue : mode JSON, `json.unmarshal` et `base64.decode` fonctionnent |
| S2 | Tenue, 8 cas sur 8 : trois provenances jugées d'un coup ; source et tâche prises dans deux provenances différentes : **refus** (la porte actuelle peut les mélanger, ADR 0000 l. 154) |
| S3 | Tenue : un refus rend le code 1. L'article lu avant l'essai disait le contraire |
| S4 | Tenue : `error: 1`, code 1 |
| S5 | Tenue : code 1 |
| S6 | **Non tenue pour la politique absente** : code **0**, bilan tout à zéro. Politique cassée : code 1 |

**Conséquence** : le code de sortie ne suffit pas. La porte devra exiger le bilan exact (`pass: 1, fail: 0, warn: 0, error: 0, skip: 0`) ; par ce critère, 16 cas sur 16.

**Règle jugée par la sonde, et son prix** (conseiller) : « au moins une provenance entièrement conforme ». Ce n'est **pas** la règle de Conforma, qui juge la plus récente : le test 7 de la 08 refuse un digest dont la provenance la plus récente n'est pas approuvée, et la règle de la sonde l'admettrait. Trois règles possibles, au choix du propriétaire :
1. aucune provenance non conforme (la plus sévère ; une seule provenance refusée bloque l'image) ;
2. la plus récente est entièrement conforme (celle de Conforma, sans son mélange de deux provenances) ;
3. au moins une est entièrement conforme (modèle SLSA, celle de la sonde).

**S7, prédiction avant le deuxième passage** : le CLI officiel signé 1.20.0, déjà sur disque (relevé du 23/11, `~/.cache/supply-chain-poc/08/kyverno-1.20.0/bin`, lu seulement), rend les mêmes 16 lignes. Confiance haute.

**S7, résultat** (24/11/2026, 21:24:06 UTC, [`sonde-2.log`](resultats/sonde-2.log)) : tenue. CLI officiel 1.20.0 (sha256 `26054ccd42f4f1ed…`, celui du journal du 23/11), 16 lignes identiques sur les sept premiers champs.

Relevés cités avec cette sonde (gestionnaires de Hermeto, langages de Syft, santé, avis de Kyverno) : [`releve-langages.log`](resultats/releve-langages.log).

**Ce que la sonde ne dit pas** : les vraies provenances de Chains ; les 20 règles de `reserve-c` et la règle de fermeture ; les durées (`scan.rego` compare des dates) ; un passage dans un pod.

## Sondes préalables, résultats ([`sondes-1.log`](resultats/sondes-1.log))

Écart de méthode : les prédictions étaient écrites dans ce fichier avant le passage, mais le commit prévu avant lui a été refusé par la garde d'isolation du worktree ; elles sont donc commitées **avec** le premier passage (`5289be89`). Pour T3b ci-dessous, la prédiction est commitée avant. *(Corrigé le 03/12 : `5289be89` ne contient que `sondes.py` et `sondes-1.log` et ne touche pas ce README ; les résultats de T1 à T3 y entrent par `6c029d29`. Les prédictions de T1 à T3 ne sont dans aucun commit de ce README, ni dans `sondes.py` ou `sondes-1.log`.)*

- **T1 : tenue.** Une seule validation refusée est rendue par politique (la première), donc **une règle par politique**. `--policy-report --output-format json` rend un résultat par politique (`pass`, `fail`, `error`) et son message, dans les deux versions.
- **T2 : tenue.** `time.now()` existe dans les deux versions. L'horloge est tout de même lue dans l'entrée : les essais doivent pouvoir la fixer.
- **T3 : non tenue.** Dès 4 enveloppes, décoder en CEL dépasse le budget par expression (1 000 000 d'unités, fixe, [documenté](https://github.com/kyverno/kyverno/blob/v1.20.0/docs/user/cel-cost-limits.md)). Le refus est une **erreur**, donc fermé. Le décodage passe dans l'enveloppe.

**T3b, prédiction (avant passage)** : énoncés et TaskRuns décodés par l'enveloppe, accès par `has()` ; 18 enveloppes passent sans erreur en moins de 10 s. Confiance moyenne. `.?champ` sur un gros objet le mesure en entier et coûte plus cher ; confiance moyenne.

**T3b : tenue** ([`sonde-taille-2.log`](resultats/sonde-taille-2.log) ; premier passage nul, politique non typée, [`sonde-taille-1.log`](resultats/sonde-taille-1.log)). 36 enveloppes, 1,5 Mo, six règles ensemble : 0,5 s, aucune erreur, dans les deux versions. `.?champ` n'a pas posé problème à cette taille. **Constat** : 1.19.2 lit un entier JSON comme `double`, 1.20.0 comme `int` ; aucune règle ne dépend du type d'un nombre.

## Jalon 1 : contrôle 7 (scan), prédictions (avant le premier passage)

Portage : [`regles_scan.py`](regles_scan.py) (6 codes, une politique par code, générées par [`generer.py`](generer.py)) ; lecture stricte du rapport : [`juger.py`](juger.py) ; oracle : [`oracle_scan.rego`](oracle_scan.rego) ; 1304 cas : [`cas_scan.py`](cas_scan.py) (ceux de `scan_test.rego`, dates aux bords, prédicats réels, et chaque champ d'un énoncé retiré ou remplacé par une valeur d'un autre type).

- **J1-1** : aucun cas `PERMISSIF` (oracle refuse, Kyverno admet). Confiance moyenne au premier passage.
- **J1-2** : les cas repris de `scan_test.rego` donnent les mêmes codes. Confiance haute.
- **J1-3** : l'oracle **admet** une entrée sans `statements` (son message lit `count(input.statements)`, indéfini) : échec ouvert de l'oracle, sans effet aujourd'hui puisque `scan-verifier.sh` écrit toujours la clé. Kyverno rend une erreur, donc refuse. Confiance moyenne.
- **J1-4** : mêmes classes en 1.19.2 et 1.20.0. Confiance haute.
- **J1-5** : quelques `PLUS-STRICT` sur les années que Rego ne sait pas compter (après 2262-04-11). Confiance moyenne.

### Résultats du jalon 1, passages 1 et 2

- **Passage 1** ([journal](resultats/parite-scan-1.20.0-1.log), 1304 cas) : **J1-1 non tenue**, 3 cas `PERMISSIF`, tous sur des dates. Rego lit, par Go, des formes que le CEL ne lit pas (virgule, plus de neuf décimales) : l'énoncé était ignoré et un scan plus ancien jugé à sa place. Le banc a fait son travail.
- **Passage 2** ([journal](resultats/parite-scan-1.20.0-2.log), 1323 cas) : 0 permissif, mais 55 écarts non classés, donc **KO selon le cadre**. Le durcissement des dates de ce passage imitait l'analyseur de Go, sans prédiction : abandonné.
- **Deux échecs ouverts de l'oracle** (constats, `scan.rego` n'est pas touché) : une KEV **sans `id`** est admise (`v.id` indéfini rend le message, donc la violation, indéfinie), et une entrée **sans `statements`** est admise. Sans effet connu aujourd'hui : le scanner écrit toujours `id`, l'enveloppe toujours `statements`.
- La sonde de souplesse ([`sonde-souplesse-1.log`](resultats/sonde-souplesse-1.log)) a été jouée sans prédiction commitée.

**Durcissement retenu, prédit avant le passage 3** : tout énoncé du bon type et du bon sujet doit avoir une date strictement lisible, sinon refus (`scan.scan_present`). Prix : un énoncé signé par le scanner mais mal daté bloque l'image jusqu'à sa purge. Écarts attendus : listés par motif dans `cas_scan.py` (`ECARTS`), avec leur raison ; tout autre écart vaut KO. Attendu : 0 `KO`, 0 `PERMISSIF`, mêmes classes en 1.19.2 et 1.20.0.

### Passage 3, et conception élargie

**Passage 3** ([1.20.0](resultats/parite-scan-1.20.0-3.log), [1.19.2](resultats/parite-scan-1.19.2-3.log)) : 0 `KO`, 0 `PERMISSIF`, 0 erreur d'évaluation ; 1163 identiques, 129 écarts tous prédits par motif, mêmes classes dans les deux versions ; contrat 31 sur 31 refusés.

**Question du propriétaire (24/11)** : « conforma est entièrement paramétrable, on peut ignorer des rules dans konflux, etc. […] Peut-on arriver au niveau de flexibilité de conforma ? » Conception retenue (conseiller) : **Kyverno juge toujours tout, l'enveloppe range**. Une règle rend désormais la liste de ses **termes** en violation (une CVE, un paquet), en JSON dans le message ; l'enveloppe ([`porte/`](porte), Go, bibliothèque standard seule) range chaque constat en violation, avertissement, exemptée ou exclue, d'après un fichier revu. Comme chez Conforma, où ce tri est du Go hors des règles ; mais ici une règle exemptée reste évaluée et visible dans le verdict. Échéance, portée (digest ou dépôt), motif et référence sont obligatoires ; une règle « intouchable » ne peut être ni exclue, ni exemptée, ni adoucie ; un réglage qui ne désigne aucune règle est refusé.

**Écarté : `PolicyException` de Kyverno**, mesurée ([`sonde-souplesse-1.log`](resultats/sonde-souplesse-1.log)), gardée en repli. Pièges : `reportResult: pass` fait ressortir une règle exemptée en `pass` ; sans condition, elle exempte tout, sans échéance ; sur une règle inconnue, elle est ignorée en silence ; granularité d'une politique, pas d'un terme. `validationActions` est sans effet en mode JSON, et `--audit-warn` diffère entre les deux versions. L'enveloppe refuse tout résultat autre que `pass` ou `fail`, et tout résultat marqué d'une exception.

### Jalon 1b : souplesse sur le scan, prédictions (avant le premier passage)

- **S1b-1** : la parité du scan par l'enveloppe en Go donne le bilan du passage 3 (au digest vide près, devenu un cas de contrat). Confiance haute.
- **S1b-2** : sur toutes les paires `include`/`exclude` de [`souplesse.py`](souplesse.py), l'enveloppe rend les mêmes violations qu'`ec validate input` (scores de précision repris de mémoire du code de Conforma). Confiance moyenne.
- **S1b-3** : `volatileConfig` (avant, pendant, après, aux bornes) : mêmes violations. Confiance moyenne, faible aux bornes.
- **S1b-4** : `effective_on` de Conforma et `adoucir` de l'enveloppe donnent un avertissement avant la date, un refus après. Confiance haute.
- **S1b-5** : exempter une seule CVE : possible ici, pas avec `scan.rego` (aucun terme). Confiance haute.

### Jalon 1b, résultats (24/11/2026, 22:05 à 22:11 UTC)

| Prédiction | Verdict |
|---|---|
| S1b-1 | Tenue ([`parite-scan-4.log`](resultats/parite-scan-4.log)) : 1162 identiques, 129 écarts prédits, 0 `KO`, 0 `PERMISSIF`, contrat 32 sur 32, mêmes classes dans les deux versions |
| S1b-2 | **Tenue au deuxième passage seulement.** Passage 1 ([journal](resultats/souplesse-1.log)) : `ec` échoue quand les réglages excluent toutes les règles, l'enveloppe **admettait** : défaut corrigé (rien de jugé = panne). Passage 2 ([journal](resultats/souplesse-2.log)) : 49 paires sur 49 |
| S1b-3 | Tenue avant, pendant et après ; 3 écarts **à l'instant exact de l'échéance** : `ec` exempte encore, l'enveloppe non (plus stricte d'un instant, classé) |
| S1b-4 | Tenue : avertissement avant la date, refus après, des deux côtés |
| S1b-5 | Tenue : une seule CVE exemptée ici ; `ec` ignore le terme, car `scan.rego` n'en rend pas |

Garde des règles intouchables : 21 réglages sur 21 refusés (exclure, exempter ou adoucir `scan`, `scan.*`, `*`, `@scan`, `scan.forme`, `scan.forme:x`, `scan.scan_present`).

| Souplesse de Conforma | Ici | Statut |
|---|---|---|
| Choisir les règles : `*`, `@collection`, `paquet`, `paquet.*`, `paquet.règle`, `paquet.règle:terme`, le plus précis l'emporte | `inclure`, `exclure` | Mesuré : 49 paires identiques ; collections et termes par tests Go |
| `volatileConfig` : dates, digest, URL d'image, référence | `exceptions` : mêmes portées, **échéance, motif et référence obligatoires** | Mesuré sur les dates ; digest et dépôt par tests Go ; `componentNames` non repris |
| `effective_on` : avertir puis refuser | `adoucir` | Mesuré |
| Règles en avertissement | niveau de la règle | Tests Go |
| `ruleData`, `data` | données du générateur | Fait (seuils) |
| `--effective-time` | `-heure`, `horloge` | Fait |
| Plusieurs sources de règles, chacune ses réglages | un seul jeu de réglages | Non repris |
| Bibliothèque de règles prêtes, fonctions de Rego, budget libre | règles à écrire, CEL, budget fixe par expression | **Perdu** |
| Formats de sortie (junit, VSA…) | JSON | Non repris |

Le service n'utilise aujourd'hui ni `exclude`, ni `volatileConfig`, ni `effective_on` (recherche dans les briques).

**Mutations.** Enveloppe : 41 vues sur 54 au premier passage ([journal](resultats/mutations-1.log), 10 nulles qui ne compilaient pas, 3 survivantes), tests complétés, puis **54 sur 54** ([journal](resultats/mutations-3.log) ; passage 2 à 52 : [journal](resultats/mutations-2.log)). Règles du scan (échantillon de 307 cas, 1.20.0 seule) : **33 vues sur 35**, 0 nulle, témoin passé ; les deux survivantes (forme du digest jugé) sont doublées par le contrat de l'enveloppe, gardées en défense. Liste choisie à la main.

## État au 24/11/2026

- **Jalon 1 (scan) : tenu**, avec les écarts prédits, classés et figés ([`ecarts-scan.json`](ecarts-scan.json)). **Jalon 1b : mesuré sur le scan seulement.** Local, hors réseau, CLI 1.20.0 et 1.19.2.
- **Reste** : jalon 2 (les 35 codes du jugement des images ; tableau porté, tenu par cosign ou sans objet à écrire d'abord), jalon 3 (bout en bout sur un Zot local, vraies signatures), puis un pod. **« Remplaçant prêt » n'est pas écrit.** (État du 24/11 ; clôture des jalons 2 et 3 local en fin de fichier.)
- **Au propriétaire** : une KEV peut-elle être exemptée par réglage, hors VEX (recommandé : non, posé ainsi) ; durée maximale d'une exception ; quelle provenance juger (trois règles) ; la décision C reste ce qu'elle est.
- **Pour l'autre session** : deux échecs ouverts de `scan.rego` (KEV sans `id`, entrée sans `statements`), sans effet connu aujourd'hui.
- **Limite de l'enveloppe** : `encoding/json` ignore la casse des clés ; deux clés qui ne diffèrent que par la casse dans un fichier de réglages ne sont pas refusées.

### Correction après relecture du conseiller (24/11/2026)

- **Trou de conception fermé** : une ligne de réglages pouvait exempter ou exclure `scan.kev_without_vex`, sans signature ni durée bornée, alors que la 07b (choix 3 et 5) n'admet qu'un VEX signé, `not_affected`, de 30 jours. `scan.kev_without_vex` et `scan.malicious` sont **intouchables par défaut**. S1b-5 (exempter un terme) reste la mesure d'un mécanisme, pas une recommandation. Les tableaux ci-dessus sont d'avant cette correction ; la garde est rejouée sur onze valeurs au lieu de sept.
- **Portée de la mesure de souplesse** : un paquet, six règles, une entrée, aucune collection ; scores de précision repris de mémoire, confirmés sur ces paires seulement.
- **Écarts figés** : les motifs admettaient deux classes et n'importe quels codes ; chaque écart est maintenant comparé à son nom, sa classe et ses codes.

**Reste, inscrit** : horloge unique (sans `-heure`, l'horloge de l'entrée n'est pas contrôlée ; au jalon 3 l'enveloppe écrit elle-même `appelant` et `horloge`, ce qui règle aussi la lecture laxiste de `contrat`) ; verdict complété (sha256 des réglages et des politiques, version de Kyverno, motif des exclusions), exigence d'audit du propriétaire ; témoin de bout en bout, une entrée qui porte un objet `PolicyException` n'exempte rien ; jalon 2 : collections tirées des annotations de la bibliothèque (`@slsa3`), souplesse rejouée sur plusieurs paquets.

## Jalon 2 : jugement des images

### Codes du service : 36, pas 35

Le verdict réel `porte-c6-reelle.json` (étape 6 de la brique 08, en cache) compte 35 succès ; `trusted_task.tagged` n'y figure qu'en avertissement (3 tâches). **36 codes** : 33 viennent des règles (`@slsa3`, `trusted_task`, `porte`), 3 de `ec` lui-même.

| Code | Sort ici |
|---|---|
| `builtin.image.signature_check`, `porte.image_signature` | cosign vérifie ; la règle exige au moins une signature |
| `builtin.attestation.signature_check` | cosign vérifie ; la règle exige au moins un énoncé |
| `builtin.attestation.syntax_check` (schéma JSON de `ec`, lu en v0.10.42) | porté par `image.forme`, plus strict ; schéma de `ec` gardé comme oracle (`json.match_schema`) |
| `attestation_type.known_attestation_type`, `.pipelinerun_attestation_found` | porté |
| `porte.construction_kata`, `.fermeture_plateforme`, `.preparation_appariee`, `.taches_vues` | porté |
| `slsa_build_build_service.slsa_builder_id_found`, `.slsa_builder_id_accepted` | porté |
| `slsa_build_scripted_build.build_task_image_results_found`, `.subject_build_task_matches` | porté |
| `slsa_build_scripted_build.build_script_used` | **règle vide dans le service** (sonde ci-dessous) ; portée pour de vrai, étapes lues dans `status.steps` |
| `slsa_provenance_available.attestation_predicate_type_accepted` | porté ; ne peut refuser qu'une v0.2, refusée avant par la forme |
| `slsa_source_correlated.source_code_reference_provided`, `.attested_source_code_reference`, `.expected_source_code_reference` | porté |
| `slsa_source_version_controlled.materials_format_okay`, `.materials_uri_is_git_repo`, `.materials_include_git_sha` | porté |
| `tasks.pipeline_has_tasks`, `.successful_pipeline_tasks` | porté |
| `trusted_task.trusted`, `.trusted_parameters`, `.valid_trusted_artifact_inputs` | porté |
| `trusted_task.tagged`, `.pinned` | porté, en avertissement |
| `slsa_build_build_service.allowed_builder_ids_provided`, `slsa_provenance_available.allowed_predicate_types_provided`, `slsa_source_correlated.rule_data_provided`, `trusted_task.data`, `.data_format` | sans objet : les données sont dans la politique générée, le générateur refuse une donnée vide ou illisible |
| `trusted_task.current`, `.future_deny_rule` | sans objet : ni `expires_on` ni `trusted_task_rules` dans la liste revue, le générateur refuse tout champ autre que `ref` |

### Oracle calibré (24/11/2026, 22:50 UTC)

[`oracle_image.rego`](oracle_image.rego) exécute les vraies règles et n'en simule que deux fonctions d'`ec` (manifestes, vérification des fermetures). [`calibrer.py`](calibrer.py) : **5 verdicts réels sur 5 redonnés exactement**, codes et termes, refus et avertissements, plus 2 témoins ([journal](resultats/calibrer-1.log)). Limite : ce ne sont pas toutes les mêmes enveloppes (3a7ca1b1 : même image, cluster d'avant le rejeu du 23/11 ; f5e6bcb0 : quatre des six ou huit jugées).

### Échecs ouverts de Conforma, mesurés sur l'oracle (22:54 UTC, [journal](resultats/sonde-conforma-1.log))

[`sonde_conforma.py`](sonde_conforma.py) part de la provenance réelle de f5e6bcb0 et y ajoute une tâche hors de la liste revue. Visible, elle est refusée (`trusted_task.trusted`). Elle est **admise** si :

| Ce qui la cache | Pourquoi (lu dans la bibliothèque, ebd3fbd2) |
|---|---|
| elle émet un résultat `X_ARTIFACT` valant `oci:…@sha256:…` | `trusted_task` passe en mode « artefacts de confiance » et ne juge plus que la chaîne de la tâche de construction |
| son étiquette `tekton.dev/pipelineTask` manque | le message de la règle est indéfini, donc pas de violation |
| son genre n'est pas `task` (`stepaction`, `Pipeline`) | la tâche n'est pas vue |

De même, une tâche **en échec** sans cette étiquette est admise, et `build_script_used` admet des constructions **sans aucune étape**. Mesuré sur les règles, **pas sur le service** : d'autres contrôles s'appliquent avant (tâches signées exigées par Tekton, admission Kyverno `tekton-references`, un seul compte crée des PipelineRuns). Le cas le plus proche du réel est une tâche signée puis **retirée** de la liste revue. Provenances signées à la main : non essayé.

### Conception

- **Entrée** écrite par l'enveloppe après cosign : `appelant {digest, depot, source}`, `horloge`, `signatures`, `provenances [{enonce, taches}]`, `fermetures {référence: [{enonce, taches}]}`. L'enveloppe décode les contenus `pipelineTask` ; un contenu illisible est une panne. Les clés de l'enveloppe et le contenu signé ne se mélangent pas.
- **Fermetures** : l'enveloppe extrait, sans juger, toute référence `{uri: oci://…, digest: sha256:…}` des résultats, vérifie sa provenance et la joint. La règle exige celle dont elle a besoin : absente, elle refuse.
- **Forme d'abord** : `image.forme` (intouchable) contrôle les champs que les règles lisent. Si elle refuse, les autres règles rendent une liste vide : le refus est acquis. Prix : le verdict ne nomme alors que la forme.
- **Sélection** d'`ec` à l'identique (seul candidat pris tel quel, sinon les plus récents, ex æquo gardés). Durcissements : provenances v0.2, autres `buildType` admis par Conforma, dates non strictes, résultats ou paramètres en double : refus. Pas de mode « artefacts de confiance » : toute tâche doit être approuvée.

### Prédictions (avant tout essai des règles)

- **I1** : aucun cas `PERMISSIF`, dans les deux versions. Confiance moyenne (le scan en avait trois au premier passage).
- **I2** : les cinq verdicts réels sont redonnés (codes et avertissements). Confiance haute.
- **I3** : le budget CEL suffit pour 8 enveloppes réelles, et pour 36 (plus gros dépôt en service). Confiance moyenne : la forme parcourt tout.
- **I4** : les cinq échecs ouverts ci-dessus sont refusés. Confiance haute.
- **I5** : sur les cas bien formés, mêmes codes que l'oracle, aux durcissements près. Confiance moyenne.
- **I6** : mêmes classes en 1.19.2 et 1.20.0. Confiance moyenne (entiers lus en double en 1.19.2).

### Passages 1 et 2 (cas écrits, 1.20.0, 24/11/2026, 23:01 et 23:05 UTC)

- **Passage 1** ([journal](resultats/parite-image-1.log)) : arrêté par l'oracle. Un paramètre en double est un conflit de Rego, qui interrompt toute l'évaluation (chez `ec`, un échec). L'oracle évalue désormais par lots et note ces cas `ERREUR-REGO`.
- **Passage 2** ([journal](resultats/parite-image-2.log)) : 372 cas, **0 `PERMISSIF`**, 238 identiques (codes, avertissements et termes), 62 refus des deux côtés par la forme, 38 refus de forme que l'oracle admet (durcissements), 13 plus stricts, 10 pannes (contenus illisibles, 4 que l'oracle ignore), 10 écarts d'avertissements ou de termes (Conforma se tait quand l'étiquette `pipelineTask` manque ; 2 termes de tâche en ligne, corrigés), 1 autre code (`builder.id` vide : schéma). Les cinq échecs ouverts sont refusés (I4). Les six verdicts réels rejoués en forme sont redonnés par l'oracle.

### Prédictions ajoutées (24/11/2026, avant ces essais)

- **I7** : sur les 117 paires `include`/`exclude` de [`souplesse_image.py`](souplesse_image.py) (collections, paquets, règles, termes, huit paquets et `porte`), mêmes violations et avertissements qu'`ec validate input`. Confiance moyenne : les scores ont été repris de mémoire et confirmés sur un seul paquet.
- **I8** : les mutations des règles d'image laisseront des survivantes, surtout dans la forme, doublée par d'autres gardes. Confiance haute ; chacune sera classée.

### Passage 3 : complet, 1.20.0 (24/11/2026, 23:07 à 23:33 UTC, [journal](resultats/parite-image-3.log))

3337 cas : 372 écrits (dont 10 sur les provenances réelles entières, jusqu'à 40 énoncés et 1,8 Mo) et 2965 altérations (chaque champ d'une provenance, de ses tâches signées ou d'une fermeture, retiré ou changé de type). Oracle : 1343 admis, 1994 refusés.

| Classe | Cas | Lecture |
|---|---|---|
| **`PERMISSIF`** (l'oracle refuse, ici admis) | **0** | |
| Identique (codes, avertissements, termes) | 1339 | dont les 10 cas réels |
| Refusés des deux côtés, ici par la forme ou par une panne | 1300 | le refus est acquis ; le verdict nomme la forme |
| Refusés ici, admis par l'oracle : forme | 540 | champ d'un autre type, date non stricte, tâche portant des champs que la plateforme n'émet pas… |
| Refusés ici, admis par l'oracle : règle | 126 | 106 fermetures altérées, échecs ouverts de Conforma, constructions sans étapes |
| Refusés ici, admis par l'oracle : panne | 8 | contenus illisibles, énoncés sans le sujet jugé (que cosign écarte avant) |
| Autres codes, avertissements ou termes | 24 | `builder.id` vide (schéma) ; étiquette `pipelineTask` absente (Conforma se tait) |

**Prix mesuré d'un jugement** : 2,0 s en 1.20.0 et 2,4 s en 1.19.2 pour 40 énoncés réels (28 politiques), 210 à 230 Mo.

### Souplesse sur neuf paquets (I7)

- Passage 0 ([journal](resultats/souplesse-image-0-interrompu.log)) : interrompu, vide. Hors réseau, `ec` réessaie chaque appel au registre (48 s par jugement) ; les deux fonctions simulées par l'oracle le sont depuis dans la copie des règles.
- Passage 1 ([journal](resultats/souplesse-image-1.log)) : 109 paires sur 117. Cinq écarts venaient de mon lecteur (un avertissement d'`ec` sans code, « Include criterion … doesn't match »), trois sont classés plus stricts. La collection `@minimal` était incomplète chez moi (8 codes sur 11) : corrigée, vue par le contrôle des annotations.
- Passage 2 ([journal](resultats/souplesse-image-2.log)) : **114 paires identiques sur 117, 3 plus strictes, 0 plus permissive** ; les 6 collections sont égales aux annotations. Les trois : `ec` réussit quand tous les constats sont exclus par leur terme, ou quand seule une règle non portée reste ; l'enveloppe échoue (« aucune règle jugée »).

**I7 : tenue aux trois écarts près, plus stricts.** Les scores de précision, repris de mémoire, sont confirmés sur collections, paquets, règles et termes.

### Provenances réelles deb et rpm (24/11/2026, 23:41 UTC, [journal](resultats/debrpm-1.log))

[`debrpm.py`](debrpm.py), hors réseau, lecture seule des copies de la brique 05 :

- **deb, 8 énoncés réels** : identique à l'oracle (`porte.fermeture_plateforme` seul, les fermetures n'étant pas jointes). La forme admet cette voie.
- **rpm** : TaskRuns réels, mais squelette de banc (ni `runSpec`, ni `builder.id` du service), donc refusé par la forme. Squelette remis à la forme du service : identique à l'oracle (admis). `kata_retire` y est admis des deux côtés : dette déjà inscrite, la porte ne connaît pas `construire-rpm`.
- **Fermeture rpm de banc** : refusée des deux côtés, ici par la forme ; cause non cherchée.
- **Aucun verdict réel rejoué sur toutes ses enveloppes exactes** : 0 sur 6 pour 3a7ca1b1, 4 sur 6 (ou 8) pour f5e6bcb0.

### Relecture du conseiller (24/11/2026) : ce qui manque pour écrire « jalon 2 tenu »

1. **Écarts à classer par motif** : le passage complet compare 3337 cas, mais ses quelque 2000 écarts ne sont rangés que par classe. Reprendre `ECARTS` de `cas_scan.py` ; les 540 refus de forme que l'oracle admet d'abord, car un faux refus s'y cacherait.
2. **Jalon 1 à rejouer** : `generer.py` (partagé) et `main.go` ont changé depuis (parité du scan, souplesse, mutations). `entree.go` n'a aucune mutation.
3. **`image.forme` n'est pas plus strict que le schéma de `ec` partout** : `builder.id` vide est refusé par le schéma, ici par une autre règle. L'oracle du schéma est la bibliothèque d'OPA, pas le validateur d'`ec`.
4. **Verdict trompeur quand la forme refuse** : les autres règles rendent une liste vide et sont rangées en `succes` sans avoir été jugées. À corriger avant tout usage (exigence d'audit du propriétaire).
5. **Hors jalon 2, mais à reprendre** : `horodatage.sh` lit les signatures dans `ec.json` ; sans `ec`, l'enveloppe devra les fournir.


**Questions au propriétaire, ajoutées** : un réglage peut-il exclure `porte.construction_kata`, `porte.fermeture_plateforme` ou `trusted_task.trusted` ? Aujourd'hui, rien ne l'interdit dans l'enveloppe, comme chez Conforma.

### Passage 4 (1.19.2) et mutations, premier passage (25/11/2026)

- **Passage 4** ([journal](resultats/parite-image-4.log)) : mêmes classes **et mêmes codes** qu'en 1.20.0 sur les 3337 cas (I6 tenue), écarts figés dans [`ecarts-image.json`](ecarts-image.json).
- **Mutations** ([journal](resultats/mutations-image-1.log)) : **117 vues sur 141, 24 survivantes** (I8 tenue). Trois causes : cas manquants (deuxième sujet, champs du builder, sujets croisés d'une fermeture…), gardes que l'enveloppe rend inatteignables (entrée malformée), et un banc trop grossier (il compare réussi ou échoué, pas les termes). Aucune n'est écartée sans essai : voir le passage suivant.

### Relevé des formes réelles (25/11/2026, 02:47 UTC, [journal](resultats/releve-formes-1.log))

[`releve_formes.py`](releve_formes.py) lit toutes les provenances v1 des caches (05, 06, 08, 10, 03 et cas réels), dédoublonnées : 67 énoncés, 106 TaskRuns. **Aucune provenance de la plateforme n'est refusée par la forme**, et chacune, jugée seule, donne le verdict de l'oracle. Refusés : 23 squelettes de banc (sans `runSpec`). En panne : une provenance BuildKit, dont le sujet n'est pas une référence d'image.

**Portée exacte** (conseiller, puis [relevé 2](resultats/releve-formes-2.log), 03:12 UTC) : des 27 provenances de la plateforme admises, **13 sont des provenances de PipelineRun (27 TaskRuns contrôlés)** et 14 des provenances de TaskRun, que la forme laisse passer sans rien y lire. S'y ajoutent 8 provenances de PipelineRun réelles copiées dans un banc (voie deb, 20 TaskRuns) : **21 provenances et 47 TaskRuns réellement contrôlés, 0 refus**. Les 20 TaskRuns sans `metadata` ni `status` viennent tous d'un banc écrit à la main (`banc-provenance`), refusé avant par la forme de la provenance : ils ne disent rien de ce qu'émet Tekton. Le champ `type` d'un résultat est facultatif dans l'API de Tekton (`omitempty`) et exigé ici : présent dans tous les résultats réels lus.

### Prédictions avant les passages suivants (25/11/2026)

- **I9** : avec les termes comparés, les cas ajoutés, les altérations de fermetures et les entrées directes, au plus **deux** des 24 mutations survivent encore. Confiance moyenne.
- **I10** : cas ajoutés : 0 `PERMISSIF`. Confiance moyenne ; le nom de sujet qui contient une arobase est le plus risqué.
- **I11** : aucune entrée malformée donnée directement aux règles (sans l'enveloppe qui la construit) n'est admise. Confiance haute.
- **I12** : jalon 1 rejoué : mêmes classes, aucune dérive. Confiance haute.
- **I13** : les mutations d'`entree.go` laisseront des survivantes au premier passage. Confiance haute.

## Jalon 3 : de bout en bout, sonde de cosign d'abord

La porte reposera sur ce que cosign **rend** : une provenance qu'il tait n'est pas jugée. Conforma lit toutes les attestations signées par la clé ; la sonde mesure si cosign 3.1.4 (celui de la porte en service) en fait autant. Zot 2.1.22 local en TLS sous le nom `sc-stockage.poc.test:5000`, dans un espace réseau et de montage vide ; clés d'essai jetables ; outils déjà épinglés par `mise`.

### Prédictions (25/11/2026, avant la sonde)

- **K1** : `cosign verify-attestation` sans `--type` ne rend pas les provenances SLSA (le type par défaut, `custom`, filtre) : un appel par type. Confiance moyenne.
- **K2** : `--type slsaprovenance1` rend **toutes** les provenances v1 signées par la clé, code 0. Confiance haute.
- **K3** : une attestation signée par une autre clé à côté d'une bonne : seule la bonne est rendue, code 0. Confiance haute.
- **K4** : le contenu rendu est, octet pour octet, l'énoncé signé. Confiance haute.
- **K5** : le nom du sujet n'est pas comparé au dépôt (seul le digest l'est). Confiance haute : c'est à la règle de le faire.
- **K6** : **masquage** : une attestation au nouveau format (bundle, referrer) à côté des attestations classiques (`.att`, celles de Chains) les cache. **Ce n'est plus une prédiction** : lu après le commit de K1 à K9, la brique 10 l'a mesuré le 03/11/2026 ([banc](../../bricks/10-independent-replay/essais/referrer-porte.sh)) : un seul bundle v0.3 d'une autre clé, et `ec` comme cosign ne trouvent plus rien, donc refusent (fermé).
- **K6 bis** (prédiction, non mesurée) : un bundle signé **par la clé de Chains** (provenance conforme plus ancienne du même digest) cache un `.att` plus récent et non conforme, chez cosign **et** chez `ec` : jugement ouvert des deux côtés si la signature d'image est elle aussi trouvée. Confiance moyenne. Une parité, à signaler à l'autre session, pas une régression.
- **K7** : aucun accès réseau hors du registre (clé publique, `--insecure-ignore-tlog`). Confiance haute : la porte en service fonctionne ainsi.
- **K8** : aucune attestation, ou registre injoignable : code non nul, et l'un se distingue de l'autre. Confiance moyenne.
- **K9** : dans la sortie d'`ec`, les signatures des attestations servent au contrôle d'horodatage ; celle de cosign les porte aussi (`signatures[].sig`). Confiance haute.

### Sonde de cosign, résultats (25/11/2026, 03:20 UTC, [journal](resultats/sonde-cosign-1.log) ; trois départs manqués du banc, certificat d'essai)

| Prédiction | Verdict |
|---|---|
| K1 | Tenue : sans `--type`, code 1 ; un appel par type. Le message d'erreur **liste les types de toutes les attestations vérifiées** |
| K2 | Tenue : 3 sur 3 |
| K3 | Tenue : autre clé, contenu altéré, `payloadType` étranger, couche illisible sont **tus**, code 0. Une couche sans l'annotation de signature fait tout échouer (fermé) |
| K4 | Tenue : octets identiques, sans espace ni nombre retouché |
| K5 | Tenue : le nom n'est pas comparé ; sans sujet au bon digest, l'énoncé est tu |
| K6 | Connu (brique 10), revu : un bundle d'une autre clé cache les `.att`, refus |
| **K6 bis** | **Tenue pour cosign** : avec un bundle signé par la clé de Chains, seul ce bundle est rendu, le `.att` plus récent est **caché**, et `cosign verify` accepte l'image. Reste à mesurer chez `ec`, et sans `.sig` du tout |
| K7 | Tenue : espace réseau vide |
| K8 | Tenue : code 1 partout ; « aucune attestation » et « image absente » ont le même message, registre injoignable et nom inconnu en ont un autre. cosign accepte les attestations d'une image **absente** du registre |
| K9 | Tenue : `signatures` (clé, signature) dans chaque ligne |

**Ce que l'enveloppe en fait (conception, avant de l'écrire)** :

1. **Types** : un premier appel avec un type qui n'existe pas donne la liste des types vérifiés ; un appel par type ; le compte doit tomber juste, sinon panne. Conforma tient compte d'un énoncé de type inconnu qui porte un `buildType` Tekton (cas `selection_buildType_v02_autre_predicat`) : n'en lire que deux serait plus permissif que lui.
2. **Bundles** : tout referrer au format bundle sur l'image ou une fermeture est une **panne** (le mélange cache des attestations). Aujourd'hui aucun en service sur `builds/sample-app` (les bundles horodatés, la VSA et le scan ont leur dépôt).
3. **Signature d'image** : `critical.type` exigé, pour qu'une attestation ne passe pas pour une signature.
4. **Verdict** : signatures de chaque enveloppe jugée, écrites comme dans la sortie d'`ec`, pour que `horodatage.sh` les lise sans changer ; sha256 des politiques, des réglages et du CLI ; motif de chaque exclusion.

### Bout en bout local : prédictions (25/11/2026, après un essai de mise au point sur 5 cas, avant le passage)

[`bout.py`](bout.py) : chaque cas est signé (clé d'essai) et écrit dans Zot comme le fait Chains (`.att`, `.sig`) ; **le vrai `ec` 0.10.42** (politique du service, chemins locaux) et l'enveloppe ([`collecte.go`](porte/collecte.go), vrai cosign, vrai Kyverno 1.20.0) jugent la même image. Essai de mise au point : 4 cas identiques sur 5, le cinquième (`aucun_enonce`) parce qu'`ec` s'arrête à la première règle.

- **L1** : aucun cas admis ici que le vrai `ec` refuse, sur les 408 cas écrits. Confiance moyenne.
- **L2** : l'oracle Rego donne les mêmes codes que le vrai `ec`, sauf sans aucune attestation (`ec` s'arrête), sur le schéma (bibliothèque d'OPA contre validateur d'`ec`) et sur les conflits de Rego (`ec` en erreur). Aucun `ORACLE-PERMISSIF` hors de ces cas. Confiance moyenne : c'est lui qui a servi d'attendu aux 3337 cas.
- **L3** : partout où l'enveloppe ne tombe pas en panne, les signatures lues par le motif de `horodatage.sh` sont les mêmes dans la sortie d'`ec` et dans notre verdict. Confiance haute.
- **L4** : un énoncé sans le sujet jugé est tu par cosign : les cas correspondants, en panne avec une entrée brute, deviennent des refus ou des admissions comme chez `ec`. Confiance moyenne.
- **L5** (bundles) : `ec` aussi ne lit que le bundle signé par la clé, et admet une image dont le `.att` plus récent est mauvais ; l'enveloppe tombe en panne. Confiance moyenne.
- **L6** (réel) : l'image 3a7ca1b1 avec ses vraies signatures (copie de la brique 10, clé d'alors) : mêmes codes que le vrai `ec` au même moment, et les signatures de l'enveloppe sont celles du `.att`. Confiance moyenne.

### Rejeux du jalon 1 et mutations (25/11/2026, 02:55 à 04:04 UTC)

- **Verdict quand la forme refuse** (réserve 4 du conseiller) : une règle qui dépend d'`image.forme` et n'a pas jugé est rangée en `nonJugees`, jamais en `succes`. Un préalable doit être intouchable (contrôlé à la lecture de `codes.json`) ; des règles non jugées sans refus : panne. La parité vérifie que **chaque code est rangé une fois et une seule**.
- **Jalon 1 : mêmes chiffres** (I12 tenue). Parité [1323 cas, 1162 identiques](resultats/parite-scan-6.log) dans les deux versions, aucune dérive ; souplesse [97 sur 97](resultats/souplesse-4.log) ; mutations des règles [33 sur 35](resultats/mutations-6.log), les deux survivantes d'avant (contrat de l'enveloppe). Le code 2 de ce dernier passage vient de `essais.sh`, modifié pendant qu'il tournait.
- **Souplesse des images** : le passage 3 s'est arrêté ([journal](resultats/souplesse-image-3.log)) : la nouvelle garde refusait le banc, qui rend toutes les règles écartables ; banc adapté, [passage 4](resultats/souplesse-image-4.log) inchangé (114 sur 117, 3 plus strictes, 0 plus permissive).
- **Mutations d'image, survivantes rejouées** ([journal](resultats/mutations-image-4.log) ; deux départs interrompus, trop lents ou trop indulgents) : sur 25 (24 et `builder.id`), **23 vues par le résultat d'une règle, 2 par un terme seul** (gardes équivalentes : une fermeture sans origine git ou au digest mal formé est refusée plus loin). **I9 tenue.**
- **Mutations Go** : `entree.go` et le préalable, premier passage 84 sur 100 ([journal](resultats/mutations-4.log), **I13 tenue**), puis [98 sur 99](resultats/mutations-5.log). Avec la collecte, premier passage [139 sur 160](resultats/mutations-7.log), puis [156 sur 163](resultats/mutations-9.log) : 7 équivalentes (un autre contrôle échoue juste après : fichier absent, cosign absent, énoncé non JSON, options vides). *(Corrigé le 03/12 : deux de ces 7 n'étaient pas équivalentes, voir « I15 tenue » plus bas ; au passage 11, les 5 survivantes le sont.)*
- **I10 et I11 tenues** sur les cas écrits ([journal](resultats/parite-image-5.log)) : 418 cas, 0 `PERMISSIF` ; 46 entrées malformées données directement, toutes refusées, témoin admis.
- **Trouvé par ces tests** : un nom de dépôt contenant `..` était accepté (image jugée, fermetures, exceptions des réglages). Forme resserrée à celle de la spécification OCI.

### Bout en bout, résultats (25/11/2026)

**Images et enveloppes réelles** (L6, 03:30 puis 04:05 UTC, [journal 2](resultats/bout-reel-2.log), [journal 3](resultats/bout-reel-3.log) ; [journal 1](resultats/bout-reel-1.log), copie des images ratée) : **L6 tenue**.

- **`f5e6bcb0`, l'image en service** (image réelle, 4 enveloppes réelles, fermeture réelle, **clé publique actuelle de Chains**, vrai cosign ; signature d'image reprise d'un verdict archivé, vérifiée par openssl sur la charge utile reconstruite) : **admise par `ec` et par l'enveloppe** ; refusée par les deux, avec les mêmes codes, sans source, avec une mauvaise révision, sans attestation de fermeture, sans signature d'image, avec une autre clé.
- **`3a7ca1b1`** (copie de la brique 10, `.sig` et `.att` réels, clé du cluster d'alors) : mêmes codes que le vrai `ec` au même moment (refusée : liste revue d'aujourd'hui). **Premier verdict archivé retrouvé avec toutes ses enveloppes** : les 6 signatures du verdict du 03/11 sont exactement celles que l'enveloppe a vérifiées.
- **`horodatage.sh` (le vrai script, jusqu'à son appel à cosign) lit notre verdict sans être modifié** : mêmes signatures que dans la sortie d'`ec`, y compris une enveloppe à deux signatures.

**Permissif trouvé par le premier passage réel, corrigé** : `ec` refuse une image absente du registre (`builtin.image.accessible`, un 37ᵉ code, absent du verdict archivé) ; l'enveloppe l'admettait sur ses seules attestations. Elle lit désormais le manifeste et compare son digest. Aucun des 3337 cas sans registre ne pouvait le voir.

**Bundles** (L5, 03:29 puis 04:06 UTC, [journal 1](resultats/bout-bundles-1.log), [journal 2](resultats/bout-bundles-2.log)) : **L5 non tenue, en mieux**. `ec` ne lit bien que le bundle signé par la clé (le `.att` plus récent et mauvais est caché), mais il **refuse** : le bundle lui cache aussi la signature d'image, et `porte.image_signature` l'exige. L'attaque échoue donc sur la porte en service ; cette règle est indispensable. `cosign verify`, lui, accepte alors l'image : ne pas s'y fier seul. L'enveloppe tombe en panne dès qu'un bundle est là ; plus stricte sur une fermeture (`ec` admet).

**Parité sur les 408 cas écrits** (03:26 à 04:13 UTC, [journal](resultats/bout-1.log), enveloppe d'avant le contrôle de l'image) :

- **L1 tenue : 0 cas admis ici que le vrai `ec` refuse.** 247 identiques (codes, avertissements, termes), 91 refusés des deux côtés (forme ou panne), 41 refusés ici et admis par `ec` (forme ou panne, motifs déjà classés), 17 plus stricts, 12 autres codes, avertissements ou termes.
- **L2 non tenue telle quelle** : l'oracle donne les codes du vrai `ec` dans 377 cas sur 408. Les 31 autres : schéma (le vrai `ec` rejette l'attestation entière, `builtin.attestation.signature_check`, zéro attestation), conflits de Rego (`ec` en erreur, 3), aucune attestation (1). **Trois cas où l'oracle admet et où `ec` refuse** : deux contenus en base64 illisible (schéma) et un registre inexistant dans ce banc ; l'enveloppe les refuse aussi. L'oracle était donc **moins strict que le vrai `ec` sur le schéma** : c'est ce que le passage suivant vérifie sur les cas altérés.
- **L3 tenue là où l'enveloppe admet** : mêmes signatures dans 377 cas ; 20 diffèrent, tous refusés ou en panne (17 où `ec` a rejeté l'attestation par le schéma ou s'est arrêté en erreur, 3 en panne ici).
- **L4 tenue** pour cette enveloppe : `sujet_second_*` mal formés sont tus par cosign et deviennent « aucune provenance », refus comme chez `ec` ; les contenus illisibles restent des pannes. (Depuis `--check-claims=false`, plus bas, les premiers sont aussi des pannes.)

### Cas altérés admis des deux côtés, face au vrai `ec` (prédiction, 25/11/2026, avant le passage)

**L7** : un cas permissif n'est possible que si l'enveloppe admet. Parmi les cas altérés que l'oracle et l'enveloppe admettent tous deux, le vrai `ec` (schéma plus sévère) en refusera quelques-uns : formats d'URI, encodages. Confiance moyenne. Chacun serait un `PERMISSIF`, à corriger dans `image.forme`.

**L7 tenue, 2 permissifs** (04:14 à 05:24 UTC, [journal](resultats/bout-admis-1.log)) : sur 586 cas altérés que l'oracle et l'enveloppe admettent, le vrai `ec` en refuse 2 (572 identiques, 12 termes) : un contenu de `byproducts` qui n'est pas du base64, seul puis devant une bonne provenance. `ec` rejette alors toute l'attestation (`builtin.attestation.signature_check`) ; l'enveloppe ne décodait que les contenus `pipelineTask`.

Cause lue dans les sources d'`ec` 0.10.42 (commit 5d22a0b5, `internal/attestation/slsa_provenance_v1.go`) et d'in-toto-golang v0.11.0 : `ec` décode toute provenance v1 dans `ProvenanceStatementSLSA1`, **des structures Go** (`content` en octets, `builder.version` en table de textes, clés lues sans tenir compte de la casse), puis valide le schéma (`format: uri` de `builder.id` compris). Ce n'est donc pas le schéma seul : `image.forme` ne peut pas tout voir.

**Les 408 cas avec l'enveloppe finale** (05:24 à 06:09 UTC, [journal](resultats/bout-2.log)) : mêmes classes qu'au premier passage, **0 permissif**.

**Passage complet figé** (04:32 et 05:01 UTC, [1.20.0](resultats/parite-image-6.log), [1.19.2](resultats/parite-image-7.log)) : 3383 cas et 47 entrées directes, 0 `PERMISSIF` face à l'oracle, **aucun écart sans motif, aucune dérive** entre les deux versions.

### Lecture comme in-toto (prédictions, 25/11/2026, avant les essais)

Correction prévue : la **collecte** décode chaque provenance v1 dans les mêmes structures Go, exige un `builder.id` absolu et un `predicateType` lu pareil avec et sans la casse ; sinon panne. Elle est placée dans la collecte, comme chez `ec`, pour que les essais sans registre continuent à juger `image.forme` seule.

- **L8** : avant la correction, plusieurs des 26 cas `lecture_*` sont `PERMISSIF` (au moins `version_nombre`, `octets_dependance`, `octets_builder`, `casse_produits`, `taskrun_octets`, `taskrun_uri_relative`, `type_masque`). Confiance bonne.
- **L9** : après, 0 permissif sur les `lecture_*` ; `octets_ligne`, `octets_vides`, `octets_reste`, `version_nulle`, `casse_produits_bons` et `taskrun_uri_autre` restent admis des deux côtés. Confiance bonne.
- **L10** : les 586 cas altérés, rejoués après : 0 permissif, 2 `PANNE-REFUS`, le reste inchangé. Confiance très bonne.
- **L11** : `f5e6bcb0` et `3a7ca1b1` gardent leurs verdicts (provenances réelles toutes lues). Confiance très bonne.

**L8 tenue** (06:13 UTC, [journal](resultats/bout-lecture-1.log), enveloppe d'avant) : **12 permissifs sur 26**. **L9 non tenue** (06:16 UTC, [journal](resultats/bout-lecture-2.log), décodage ajouté) : 11 corrigés, **il en reste 1, `type_masque`**, et il dit autre chose que ce que j'attendais : notre porte n'a vu **qu'une** attestation sur deux. cosign 3.1.4 en a tu une qu'`ec` lit. Une attestation tue peut être la plus récente et la mauvaise.

### Ce que cosign tait (prédictions, 25/11/2026, avant la sonde et le rejeu)

- **K10** : avec son contrôle des sujets (par défaut), cosign 3.1.4 tait sans erreur toute attestation dont l'énoncé a un champ inconnu au sommet, dès qu'une autre est vérifiée. Confiance bonne.
- **K11** : avec `--check-claims=false`, il rend tout ce que la clé a signé, autre sujet compris. Confiance moyenne (le filtre de type lit aussi l'énoncé).
- **K12** : une attestation d'une autre clé reste tue avec `--check-claims=false`. Confiance bonne.
- **K13** : un énoncé illisible signé par la clé donne alors une erreur, pas un silence. Confiance moyenne.
- **L12** : avec l'enveloppe actuelle, `lecture_tue_champ`, `lecture_tue_sujet` et `lecture_tue_type` sont `PERMISSIF` (`ec` juge la plus récente, mauvaise ; nous, la bonne). Confiance bonne pour `champ`.
- **Correction prévue si K11 et K12 tiennent** : `--check-claims=false` pour les attestations, et l'enveloppe, qui vérifie déjà le sujet elle-même (panne s'il manque), devient seule à le faire. **L13** : plus de permissif ; une attestation signée par la clé pour une autre image devient une panne (plus strict qu'`ec`, qui l'ignore) ; `f5e6bcb0` et `3a7ca1b1` inchangées.

### Ce que cosign tait, résultats (25/11/2026)

**Sonde** (06:19 UTC, [journal](resultats/sonde-sujets-1.log)) :

- **K10 tenue, et plus large** : cosign 3.1.4 tait sans erreur, à côté d'une bonne attestation, toute attestation **signée par la clé** dont il ne lit pas l'énoncé : champ inconnu au sommet ou dans un sujet, second sujet mal formé, `predicate` en liste, énoncé illisible. Constat, sans la cause lue : la commande cosign 3.1.4 rend une attestation là où `ec` 0.10.42, qui appelle la bibliothèque cosign 3.0.4, en lit deux.
- **K11 tenue pour l'autre sujet seulement** : avec `--check-claims=false`, l'attestation d'un autre sujet est rendue ; celles qu'il ne lit pas donnent une **erreur**, donc une panne : c'est ce qu'il nous faut. **K12 et K13 tenues.**
- Une attestation de la clé sous un autre `payloadType` reste tue, par cosign et par `ec` (`lecture_tue_genre`, identique des deux côtés). Chains n'en émet pas.

**L12 tenue pour deux cas sur trois** (06:20 UTC, [journal](resultats/bout-lecture-3.log)) : `tue_champ` et `tue_type` étaient **admis à tort**. `tue_sujet` : `ec` la tait aussi (`SUBJECT: []` lu à la place de `subject`). Vu chez `ec` au passage : il **ignore** une attestation signée par Chains au sujet illisible ou d'une autre image, même plus récente ; l'oracle, lui, refuse.

**Correction** : `--check-claims=false` pour les attestations ; le sujet est contrôlé par l'enveloppe seule (panne s'il manque) ; un type vide est une panne. **L9 et L13 tenues** (06:21 UTC, [journal](resultats/bout-lecture-4.log)) : 31 cas, **0 permissif**, 5 plus stricts qu'`ec` (pannes). **L11 tenue** (06:22 UTC, [images réelles](resultats/bout-reel-4.log), [bundles](resultats/bout-bundles-3.log)) : `f5e6bcb0`, `3a7ca1b1` et le verdict archivé inchangés.

**Prédiction I14** (avant le passage) : hors registre, 3383 + 32 cas, 0 `PERMISSIF`, aucun écart sans motif, mêmes classes dans les deux versions ; seul changement d'un ancien cas : les 3 `AUTRES-CODES` (`builder/id:texte`) passent en `FORME-REFUS`. **I15** : mutations Go de la collecte, 20 à 24 nouvelles, toutes vues par les tests sauf au plus 2 équivalentes.

### Toute la famille « devant une bonne » et le compte des attestations (25/11/2026, demandes du conseiller)

Le passage `admis` ne garde que les cas admis **hors registre**, où l'enveloppe voit les deux énoncés ; une attestation tue transforme justement un refus hors registre en admission en ligne. Il ne pouvait donc pas voir cette classe. Deux ajouts :

- motif `devant` de `bout.sh parite` : les 513 cas « énoncé abîmé et plus récent, devant une bonne provenance », **admis ou non** ; les familles à un seul énoncé ne risquent rien (tu = refus) ;
- classe éliminatoire `KO COMPTE` : sans panne, `ec` lit plus d'attestations que nous. `lecture_type_masque_2` sortait `IDENTIQUE` avec 2 contre 1 : le signal existait, il n'était pas lu.

Le verdict porte désormais l'empreinte de **cosign** (`juge.cosign`) : il dépend de ce que cosign tait. Les mutations d'image du passage 5 ont été arrêtées ([journal](resultats/mutations-image-5-interrompu.log), 68 vues sur 68 à ce stade) : elles portaient sur les règles d'avant `URI_BUILDER`.

Prédictions, avant les passages :

- **L14** : `devant`, enveloppe corrigée : 0 `PERMISSIF`, 0 `KO COMPTE`. Confiance bonne. Témoin : avec l'enveloppe d'avant (`44f86f47`), `devant:predicate` et `devant:subject` en donnent au moins un. Confiance bonne.
- **L15** : les 9 cas `lecture_autre_*` (attestation d'un autre type à l'en-tête illisible) : 0 permissif ; le témoin admis des deux côtés, les en-têtes illisibles en panne. Confiance bonne.

**L15 tenue** (06:42 UTC, [journal](resultats/bout-lecture-5.log)) : 9 cas, 0 permissif ; témoin et `_type` inconnu admis des deux côtés, les 7 en-têtes illisibles en panne. Chez `ec` : un en-tête non décodable rejette tout (`type_nombre`), un sujet ou un prédicat illisible fait **ignorer** l'attestation (5 cas).

**Témoin de L14 tenu** (06:42 UTC, [journal](resultats/bout-devant-temoin.log)) : avec l'enveloppe d'avant, `devant:predicateType:objet` est `PERMISSIF` ; le motif `devant` voit bien la classe que `admis` ne voyait pas. Au passage, 11 cas `devant:subject…` : `ec` admet, parce qu'il ignore une provenance signée par Chains, plus récente et au sujet illisible.

**L14 tenue** (06:45 à 07:42 UTC, [journal](resultats/bout-devant-1.log), enveloppe `17a3135a`) : les 513 cas `devant`, **0 `PERMISSIF`, 0 `KO COMPTE`** ; 219 identiques, 180 refusés des deux côtés, 114 plus stricts (99 par la forme, 15 pannes). Les 12 cas où l'oracle refuse et où le vrai `ec` admet sont ceux où `ec` ignore la provenance la plus récente (sujet ou prédicat illisible) : ici, une panne.

**I14 tenue** (07:11 et 07:42 UTC, [1.20.0](resultats/parite-image-8.log), [1.19.2](resultats/parite-image-9.log)) : 3424 cas (3383, 32 `lecture_*` prédits et 9 `lecture_autre_*` ajoutés depuis) et 47 entrées directes, **0 `PERMISSIF`, 0 `KO`, aucun écart sans motif, mêmes classes cas par cas dans les deux versions** ; seul changement d'anciens cas : les 3 `builder/id:texte`, d'`AUTRES-CODES` à `FORME-REFUS`. La comparaison avec 1.19.2 est gardée (choix du propriétaire, 25/11).

**L10 tenue, à un cas près** (06:32 à 07:46 UTC, [journal](resultats/bout-admis-2.log)) : 586 cas, **0 `PERMISSIF`**, les 2 cas fautifs en `PANNE-REFUS`, 12 termes, et 571 identiques au lieu de 572 : le 572ᵉ (`fermeture:…/byproducts/0/content:texte`) est une panne chez nous et admis par `ec`, qui ne décode pas les attestations de fermeture (déjà vu avec `lecture_fermeture_octets`, pas reporté dans ma prédiction).

**I15 tenue** (07:42 UTC, [journal](resultats/mutations-10.log)) : 178 vues sur 185, les 7 survivantes sont les mêmes qu'avant ; aucune des 22 nouvelles ne survit. Deux des 7 n'étaient pas équivalentes (énoncé suivi d'une seconde valeur JSON, lu hors de `lireBrut`) : deux tests ajoutés, passage 11 à suivre. **Passage 11** (07:47 UTC, [journal](resultats/mutations-11.log)) : 180 vues sur 185 ; les 5 survivantes sont équivalentes (fichier ou binaire absent, délai dépassé, ligne de cosign illisible : un autre contrôle échoue juste après).

**Mutations d'image sur les règles finales** (prédiction, avant le passage, en deux moitiés autour du scan de 09:30 UTC) : **I16**, toutes vues par le résultat d'une règle, sauf les 2 gardes équivalentes déjà connues (vues par un terme) et au plus 2 autres ; la garde `URI_BUILDER` est vue par un cas `lecture_taskrun_uri_*`.

**Tous les cas écrits, enveloppe corrigée** (07:46 à 08:29 UTC, [journal](resultats/bout-3.log)) : 449 cas face au vrai `ec`, **0 `PERMISSIF`, 0 `KO COMPTE`** ; 254 identiques, 115 refusés des deux côtés, 54 refusés ici et admis par `ec` (39 par la forme, 15 pannes), 17 plus stricts, 9 autres codes, avertissements ou termes. Neuf anciens cas changent de classe, tous vers une panne : sept étaient déjà refusés ; `fermeture_abimee_et_bonne` et `fermeture_bonne_et_abimee` étaient admis et bloquent désormais (une attestation illisible à côté d'une bonne, que cosign taisait) : plus strict qu'`ec`, voulu.

## Répétition locale de l'essai dans un pod (prédictions, 25/11/2026, avant l'essai)

Aucun cluster. [`repetition.py`](repetition.py) met l'enveloppe, Kyverno et cosign dans une racine vide en lecture seule (trois binaires statiques, politiques en fichiers), utilisateur 65532, `/tmp` de 256 Mo, environnement réduit à `HOME` et `TMPDIR`, comme le Job de la porte en service. Nouveau dans l'enveloppe : `juger -a-conclure` dépose le verdict et rend 0 sur un refus, pour que les autres contrôles du Job tournent ; `conclure` ne rend 0 que si ce verdict admet **cette** image (aujourd'hui, le succès d'`ec` se lit dans ses journaux ; là, un conteneur échoue). Les plafonds de mémoire, la résolution de noms du cluster et la ConfigMap restent à mesurer dans un vrai pod.

- **M1** : les verdicts sont ceux de `bout.py`, au champ près (hors heure), codes de sortie compris. Confiance moyenne (Kyverno ou cosign peuvent écrire hors de `/tmp`).
- **M2** : rien ne reste dans `/tmp` après un jugement. Confiance moyenne.
- **M3** : moins de 512 Mo par processus. Confiance bonne (230 Mo mesurés pour Kyverno).

**M1 à M3 tenues** (08:59 UTC, [journal 2](resultats/repetition-2.log) ; [journal 1](resultats/repetition-1.log), cinq noms de cas inexistants et un témoin qui n'écrivait rien) : 12 cas, **verdicts de `bout.py` au champ près**, dont la voie deb, 36 énoncés, l'attestation que cosign ne lit pas et une fermeture absente ; `conclure` rend 0 pour « admis » seulement, et 3 pour une autre image. Témoins : aucun shell, racine et configuration en lecture seule (écriture refusée). Rien ne reste dans `/tmp` ; 1,8 à 2,0 s par jugement ; 194 Mo au plus par processus (plafond du Job en service : 1 Go pour `ec`). Racine : 405 Mo, dont 249 pour la commande Kyverno.

Reste pour un vrai pod : ConfigMap (28 politiques et `codes.json` : 513 Ko, plafond 1 Mio), résolution de noms et politique réseau du cluster, plafonds de mémoire, image poussée dans Zot, et le contrôle du scan : `scan-verifier.sh` écrit `{digest, statements}`, que l'enveloppe ne lit pas encore (elle lit l'entrée du banc). `scan-verifier.sh` et `vsa.sh` gardent le contrôle des sujets de cosign 3.1.4 : un scan signé que cosign ne sait pas lire y serait tu, et le précédent jugé (lu, non mesuré).

**I16 tenue** (11:22:29 UTC, journaux [première](resultats/mutations-image-6.log) et [seconde moitié](resultats/mutations-image-7.log)) : 139 vues par le résultat d'une règle sur 142, les 2 gardes équivalentes déjà connues, et **une survivante** : la liste des `builder` acceptés dans une fermeture. Défaut du banc, créé par la correction `URI_BUILDER` : le seul cas (`fermeture_builder`, identifiant `x`) est désormais arrêté par la forme, plus rien n'exerçait la liste. Cas ajouté : `fermeture_builder_adresse` (`https://autre.example/x`). Détail manqué : la garde `URI_BUILDER` est vue par `builder_vide`, pas par le cas prédit ; retirer la garde entière ne prouve donc pas la sévérité du motif. Mutation ajoutée (motif remplacé par « non vide »).

**Prédictions** (avant les passages) : **I17**, la survivante est vue par `fermeture_builder_adresse`, la mutation fine par un cas `lecture_taskrun_uri_*` ; ce cas est `IDENTIQUE` face à l'oracle dans les deux versions et au vrai `ec` (refus par `porte.fermeture_plateforme`) ; rien d'autre ne change de classe (3425 cas). **I18**, mutations Go avec `conclure` et `deposer` : 0 à 4 nouvelles survivantes, les 5 équivalentes inchangées.

## Lecture du scan (prédictions, 25/11/2026, avant l'essai)

Dans le Job en service, `scan-verifier.sh` écrit `{digest, statements}` et `ec validate input` le juge. `porte juger -scan f.json` lit ce même fichier : le Job ne change que ce conteneur. Lecture stricte : une seule valeur JSON, ces deux clés seules, digest de l'image jugée, aucune clé en double à aucune profondeur (sinon panne). [`scan_fichier.py`](scan_fichier.py) donne le même fichier au vrai `ec validate input` (la politique en service, heure du système) et à l'enveloppe : tous les cas de `cas_scan.py`, dates décalées à l'heure du passage, et des fichiers bruts malformés.

- **S1** : 0 `PERMISSIF`. Confiance moyenne (textes que Go lit et qu'`ec`, qui passe par YAML, refuserait : codets isolés, octets invalides, caractère nul, profondeur).
- **S2** : hors fichiers bruts, mêmes classes qu'à la parité du scan (`IDENTIQUE`, `AUTRES-CODES`, `PLUS-STRICT` sur les dates), aucune panne de l'enveloppe quand `ec` admet.
- **S3** : clés en double, l'enveloppe est en panne ; `ec` en admet au moins une (dernière valeur).
- **I18 étendue** : les mutations Go portent aussi sur `-scan` (une vingtaine de plus) ; 0 à 4 nouvelles survivantes.

**S1 et S3 tenues, S2 en partie** (11:27 UTC, enveloppe `3c53a957`, journaux [bruts](resultats/scan-fichier-1.log) et [complet](resultats/scan-fichier-2.log)) : **1352 fichiers, 0 `PERMISSIF`** ; 1171 identiques, 54 mêmes refus sous d'autres codes, 91 plus stricts, 36 pannes là où `ec` refuse ou tombe aussi. Clés en double : `ec` garde la dernière valeur et admet 7 fichiers sur 12 ; l'enveloppe, panne. Hors bruts, mêmes classes que la parité du scan, sauf 4 dates à un chiffre que le banc ne décale pas (aucune permissive) et 3 refus devenus pannes. S2 manquée : 8 pannes de l'enveloppe quand `ec` admet, toutes des entrées sans liste `statements`.

**Échec ouvert de Conforma, élargi** : `ec validate input` admet aussi `null`, `[]`, `3`, `"x"`, `{}` et `statements` absent, nul, nombre ou booléen (`count(input.statements)` indéfini, la règle `scan_present` se tait). `scan-verifier.sh` écrit toujours une liste ; seule une faute du script ou un autre auteur du fichier l'atteindrait.

## Le Job, à sec (prédictions, 25/11/2026, avant l'essai)

[`pod.py`](pod.py) assemble la couche (trois binaires, 404 Mo, deux assemblages identiques) et dérive le Job de [celui en service](../../bricks/08-trust-plane/politique/porte-job.yaml) : seuls changent les deux conteneurs qui appelaient `ec`, plus un conteneur `conclure`. Le verdict va dans `/partage/ec.json`, que `horodatage.sh` lit tel quel. Politiques dans deux ConfigMaps **immuables** au nom lié au contenu (502 Kio, 49 % du plafond, et 15 Kio) : rien ne change entre l'empreinte et le jugement. Rien n'est appliqué, aucun registre touché.

[`repetition.py`](repetition.py) rejoue ces conteneurs, avec leurs arguments, variables et montages (ConfigMaps montées comme par kubelet, par liens), et les scripts du service sans retouche (`scan-verifier.sh`, `horodatage.sh`), dans des racines en lecture seule.

- **M4** : 12 cas, mêmes verdicts que `bout.py` ; `horodatage.sh` extrait autant de signatures que d'attestations jugées. Confiance moyenne (Kyverno et les liens des ConfigMaps).
- **M5** : scan, 9 cas, le conteneur `scan` rend le verdict et les codes d'`ec validate input` sur le fichier écrit par `scan-verifier.sh`.
- **M6** : `recent_illisible_kev` (scan plus récent, signé, avec une KEV, au sujet illisible) : `scan-verifier.sh` n'en lit qu'un sur deux, et **les deux** admettent l'ancien. Ce serait un défaut du script en service, pas de la porte Kyverno ; jusqu'ici lu, non mesuré.

**M4 à M6 tenues** (11:33 UTC, [journal 4](resultats/repetition-4.log) ; [journal 3](resultats/repetition-3.log), arrêté par mon délai de 118 s) : 0 écart. 12 images : verdicts de `bout.py` au champ près, `horodatage.sh` extrait 2, 1 ou 36 signatures, autant que d'attestations jugées, et 0 pour les deux pannes. 9 scans : verdict et codes d'`ec validate input` sur le même fichier. Les politiques montées par liens, comme par kubelet, sont lues.

**Défaut du script en service, mesuré** (M6) : deux scans signés par la bonne clé, l'ancien propre, le plus récent avec une KEV et un sujet illisible. cosign 3.1.4 tait le second sans erreur, `scan-verifier.sh` écrit `LECTURE|1`, et `ec` comme l'enveloppe admettent l'ancien. Il faut la clé du scanner pour l'écrire : c'est une panne du scanner qui passerait inaperçue, pas une attaque. Le correctif (contrôle des sujets coupé, comme dans l'enveloppe) appartient à la 07a.

**I17 tenue pour les mutations** (11:34:30 UTC, [journal](resultats/mutations-image-8.log)) : la survivante vue par `fermeture_builder_adresse`, la mutation fine par `lecture_taskrun_uri_relative`. Mutations d'image au total : **141 vues par le résultat d'une règle sur 143, 2 gardes équivalentes**.

## Rejeu sur le binaire final (conseiller, 25/11/2026 ; prédictions avant lecture)

Les 449, 586 et 513 cas face au vrai `ec` ont été mesurés sur `6b716aa0` et `17a3135a`. Le code qui juge n'a pas changé depuis, mais `main.go` si (empreinte de cosign, `conclure`, `-scan`, qui a réécrit `entreeDe`) : `porte/` est gelé à `3c53a957` et ces passages sont rejoués. Ce qui ne finit pas avant 13:15 UTC garde son ancienne empreinte, écrite.

- **L16** : `bundles`, `reel`, `devant`, écrits (450, un cas de plus), `admis` : mêmes classes cas par cas, 0 `PERMISSIF`, 0 `KO COMPTE`.

**Réserve sur le scan** : `-scan` lit le fichier de `scan-verifier.sh`, donc hérite du silence de cosign (M6) ; l'image le ferme (`--check-claims=false`), le scan non. C'est une parité avec Conforma, pas un durcissement. Faire collecter le scan par l'enveloppe le corrigerait sans toucher à la 07a : question au propriétaire, rien n'est construit.

**Reste pour un vrai pod** : image poussée dans Zot, résolution de noms et politique réseau, plafonds de mémoire ; ConfigMap de 502 Kio par `create` ou `--server-side` (un `kubectl apply` côté client recopie le contenu dans une annotation bornée à 256 Kio) ; `juger()` de `politique.sh` lit la forme JSON d'`ec` (`.components[].violations`), à adapter dans un fichier partagé.

**I18 tenue** (passage [13](resultats/mutations-13.log), départ 11:41:43 UTC ; [12](resultats/mutations-12.log) : 4 mutations ne compilaient pas, réécrites) : **211 vues sur 216**, aucune nouvelle survivante ; les 5 sont les équivalentes déjà connues.

**I17 tenue** (binaire `3c53a957`, [image](resultats/parite-image-10.log) 12:40:02 UTC, [scan](resultats/parite-scan-7.log) 12:46:05 UTC) : 3425 cas d'image et 47 directes, 1323 de scan, **0 `PERMISSIF`, 0 `KO`**, mêmes classes cas par cas en 1.20.0 et 1.19.2 et qu'aux passages précédents ; un `IDENTIQUE` de plus, `fermeture_builder_adresse`, identique aussi face au vrai `ec` ([journal](resultats/bout-fermeture-1.log)).

**L16 tenue** : `3c53a957`, mêmes classes, mêmes codes et même rapport à l'oracle, cas par cas, que sur `6b716aa0` et `17a3135a`. Écrits [450](resultats/bout-4.log) (12:53:09 UTC), devant [513](resultats/bout-devant-2.log) (12:55:45), altérés [586](resultats/bout-admis-3.log) (13:03:25) : **0 `PERMISSIF`, 0 `KO COMPTE`**. [Bundles](resultats/bout-bundles-4.log) et [images réelles](resultats/bout-reel-5.log) inchangés. Souplesse : scan [97 sur 97](resultats/souplesse-5.log), image [114 sur 117, 3 plus strictes, 0 plus permissive](resultats/souplesse-image-5.log), comme avant.

## Clôture des jalons 2 et 3 local (25/11/2026, binaire `3c53a957`)

**Tenus, avec réserves.** Aucune recommandation d'adoption, « remplaçant prêt » reste interdit avant un vrai pod, et la décision C (ADR 0000) n'est pas rouverte.

| Mesure, binaire final | Résultat |
|---|---|
| Face au vrai `ec`, de bout en bout (registre jetable, vraies signatures d'essai) | 1549 cas, 0 admis à tort, 0 attestation lue par `ec` seul |
| Images réelles (`f5e6bcb0`, `3a7ca1b1`) | mêmes verdicts que `ec` |
| Hors registre, face aux règles Rego, Kyverno 1.20.0 et 1.19.2 | 3425 cas d'image, 47 entrées directes, 1323 cas de scan, 0 admis à tort |
| Fichier de scan, face à `ec validate input` (binaire identique) | 1352 fichiers, 0 admis à tort |
| Mutations | règles d'image 141 sur 143, enveloppe 211 sur 216, règles de scan 33 sur 35 (25/11 04:32, règles inchangées depuis) ; les autres sont équivalentes, ou arrêtées par le contrat de l'enveloppe |
| Conteneurs du Job répétés sans cluster | 12 images et 9 scans, 0 écart |

**Réserves.**
1. Les trois défauts trouvés de bout en bout (image absente, décodage, attestation tue) étaient dans la **collecte autour de cosign**, aucun dans les règles : c'est la partie à surveiller à chaque montée de cosign.
2. Plus strict que Conforma par choix (dates, forme, clés en double, tâches en double) : une provenance inhabituelle est refusée, pas admise.
3. Scan : parité avec Conforma, non durci (M6).
4. Rien n'est mesuré dans un vrai pod ; l'oracle est `ec` 0.10.42 et la bibliothèque v1.0.28, une version plus récente n'est pas couverte.
5. Deux passages du banc avaient un angle mort (le motif `admis` filtrait par l'admission hors registre ; `URI_BUILDER` cachait un cas) : trouvés par relecture et par mutation. Il peut en rester.

**À signaler aux briques en service** (rien n'y est modifié) : `ec` ignore une provenance signée plus récente au sujet illisible ou d'une autre image ; tâche non approuvée admise par un résultat `X_ARTIFACT`, sans étiquette `pipelineTask`, ou de genre autre que `task` ; `build_script_used` vide ; KEV sans identifiant ; entrée de scan sans liste `statements` ; scan plus récent tu par cosign (M6) ; `scan-verifier.sh` et `vsa.sh` gardent le contrôle des sujets de cosign 3.1.4.
