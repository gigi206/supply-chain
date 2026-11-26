# Étape 6, troisième partie : construire-deb et pipeline sample-app-deb sur l'image 627a3614, prédictions (2026-11-26T21:10:40Z)

Écrites avant tout lancement de [`construction-go.sh`](../construction-go.sh), et commitées avant lui. Gabarits de la 06 inchangés ;
le cache de s4d est lu sans y écrire ; les déclencheurs en service ne sont pas touchés. Accords nommés : signature de
`construire-deb` ; son bundle dans Zot ; signature de la pipeline ; son bundle ; puis (étapes à écrire) les PipelineRuns.

## prealables (hôte, Zot jetable 127.0.0.1:5080)

- **C1.** Témoins des tâches de la 06 : `construire-deb` versionnée de la 06 égale au rendu du cache de s4d (signature exceptée) et
  vérifiée ; `preparer-deb` versionnée vérifiée ; leurs bundles reproduits dans le Zot jetable : `3726ff0b` et `588617b8`.
- **C2.** Témoin de la pipeline de la 06 : rendu avec les références de la 06 identique octet pour octet au rendu du cache ;
  `pipeline.ref` du cache = `ed471138` (celui du TriggerTemplate) ; signature vérifiée ; contenu = rendu ; copie altérée refusée ;
  bundle `ed471138` reproduit.
- **C3.** `construire-deb` 07d (rendu de `deb-go.sh`) : image `627a3614` ; 2 lignes de différence avec le rendu de la 06 (l'image).
- **C4.** Pipeline 07d rendue avec un `construire-deb` factice : exactement 3 valeurs changées par rapport à la 06, fermeture deb
  (`bb7599a2` → `e47f8719`), packaging (`f0ed7a71` → `b11c99a9`) et `construire-deb` (`3726ff0b` → factice).

## signer_tache, bundle_tache, signer_pipeline, bundle_pipeline (accords)

- **T1-T4.** `construire-deb` 07d signée une fois, vérifiée, contenu = rendu, copie altérée (image) refusée, deux poussées dans le
  Zot jetable au même digest : BUNDLE PRÉDIT ; signature versionnée `deb/construire-deb.signee.yaml` de la 07d.
- **U1-U2.** Deux poussées sous `tekton/tasks/construire-deb:07d`, digest prédit.
- **Liste revue (à la main, entre U et Q).** Référence ajoutée sous `construire-deb` dans `08-trust-plane/politique/porte/taches.yml`,
  commit à relire par le propriétaire ; `signer_pipeline` refuse une `construire-deb` absente de la liste.
- **Q0-Q4.** Pipeline rendue avec ce bundle (2 lignes de différence avec le rendu factice), signée une fois, vérifiée, contenu =
  rendu, copie altérée (packaging) refusée, BUNDLE PRÉDIT ; signature versionnée `deb/sample-app-deb.signee.yaml`.
- **V1-V2.** Deux poussées sous `tekton/pipelines/sample-app-deb:07d`, digest prédit.

## Additif du 2026-11-26T21:11:02Z : premier passage de prealables arrêté par le script

`construction-go-prealables.log` s'arrête après C3, sans ligne KO : sous `set -o pipefail`, le `diff` de C4 (code 1 quand les
fichiers diffèrent) faisait échouer l'affectation et `set -e` arrêtait le script. Le diff lu à la main est celui de C4 (3 valeurs :
fermeture, packaging, `construire-deb`). Correction : `diff … || true` dans C4 et dans Q0. C1 à C3 tenues. Aucune prédiction ne
change ; le passage suivant s'écrit en `-2`.

## Additif du 2026-11-26T21:11:16Z : deuxième passage de prealables arrêté par le script

`construction-go-prealables-2.log` : C1 à C3 tenues ; C4 en KO sur la forme de la valeur attendue, écrite avec les lignes `<`
regroupées puis les `>` (et la fermeture en digest complet), alors que `diff` alterne `<` et `>` par valeur. Les trois valeurs
changées sont celles de C4. Correction : valeur attendue dans l'ordre de `diff`, fermeture sur 8 caractères. Aucune prédiction ne
change ; passage suivant en `-3`.

## Additif du 2026-11-26T21:15:13Z : prealables, troisième passage

C1 à C4 tenues (`construction-go-prealables-3.log`) : bundles de la 06 `3726ff0b`, `588617b8` et `ed471138` reproduits dans le Zot
jetable depuis les signatures versionnées et le cache ; `construire-deb` 07d ne diffère que par l'image ; pipeline 07d : trois
valeurs changées (fermeture `e47f8719`, packaging `b11c99a9`, `construire-deb`). Suite : signature de `construire-deb`, sur accord.

**À faire avant l'accord du PipelineRun** (avis du conseiller) : rejouer sur l'hôte les sections de `preparer-deb` sur
`b11c99a9` et `e47f8719` tirés par digest, et comparer l'arbre aux entrées de l'essai (chercher une constante dans
`preparer-deb.yaml`) ; lire l'effet d'un digest neuf sans VSA ni scan sur les alertes et les KPI ; écrire `e47f8719` et les bundles
publiés en constantes du script ; comparaison sur le verrou de la variante ; dry-run serveur du PipelineRun.

## Additif du 2026-11-26T21:16:19Z : signer_tache

T1 à T4 tenues (`construction-go-signer_tache.log`, accord « J'autorise ») : `construire-deb` 07d signée une fois à 21:16:07Z,
contenu signé égal au rendu, copie altérée (image) refusée ; signature versionnée `deb/construire-deb.signee.yaml` (`73ca03a5…`).
**BUNDLE PRÉDIT : `tekton/tasks/construire-deb@sha256:fc29f22135579b10b6f725118106dde69d0d10a0624d97784e60c68de49bfbcb`.**

## Additif du 2026-11-26T21:19:19Z : bundle_tache, liste revue

U1 et U2 tenues (`construction-go-bundle_tache.log`, accord « J'autorise ») : `tekton/tasks/construire-deb@sha256:fc29f221…` sous
`:07d`, deux poussées, égal au BUNDLE PRÉDIT. Liste revue de la 08 : `fc29f221` ajoutée à la main sous `construire-deb`,
`3726ff0b` gardée (motif en commentaire) ; lue par yq et par la fonction `listee` de `commun.sh`. Commit à relire par le
propriétaire avant toute poussée git ; la ConfigMap `porte` du cluster n'est pas changée.

## Additif du 2026-11-26T21:20:04Z : signer_pipeline

Q0 à Q4 tenues (`construction-go-signer_pipeline.log`, accord « J'autorise ») : `construire-deb@fc29f221` lue dans la liste revue ;
pipeline 07d signée une fois à 21:19:52Z, contenu égal au rendu, copie altérée (packaging) refusée ; signature versionnée
`deb/sample-app-deb.signee.yaml` (`1e38dfd4…`). **BUNDLE PRÉDIT : `tekton/pipelines/sample-app-deb@sha256:517161f10f779091f26f010b62b007e7472ac5ebd4339c26ad1fd2835e2b3e9b`.**

## Additif du 2026-11-26T21:20:50Z : bundle_pipeline

V1 et V2 tenues (`construction-go-bundle_pipeline.log`, accord « J'autorise ») : `tekton/pipelines/sample-app-deb@sha256:517161f1…`
sous `:07d`, deux poussées, égal au BUNDLE PRÉDIT. Le TriggerTemplate `declencheurs/sample-app-deb` reste sur `ed471138`.

## Additif du 2026-11-26T21:22:00Z : prédictions de l'étape `preparer` (hôte seul, lecture anonyme de Zot), avant son lancement

Sur avis du conseiller : `preparer-deb` n'a jamais tourné sur `b11c99a9` et `e47f8719`. Ses sections sont jouées sur l'hôte comme
dans `s4d.sh prealables` (outils de l'hôte, go 1.26.10 de l'image de prefetch, `unshare -rn`), sur les artefacts tirés par digest.
- **R1.** `preparer-deb` versionnée égale au rendu du cache de s4d ; aucune constante de la 06 (162, `bb7599a2`, `f0ed7a71`,
  `1.0.0-2`) dans son gabarit.
- **R2.** Fermeture tirée : 163 fichiers, 158 `.deb`.
- **R3.** Confrontation : « 158 paquets, sha256, taille et chemin identiques, aucun autre fichier dans le pool ».
- **R4-R5.** Après assemblage : `debian fermeture src verrou-deb.txt`, **contenu égal aux entrées du pod d'essai** (donc le deb de
  l'essai `7d39e428` vaut pour les vraies entrées) ; fichiers de `debian/` en 0644, `rules` en 0755.
- **Non rejoué** : les sections sous le busybox de l'image (mesurées en 06 ; `preparer-deb` et ses images ne changent pas).

## Additif du 2026-11-26T21:22:35Z : preparer, premier passage, 1 écart

`construction-go-preparer.log` (gardé) : R1 à R4 tenues (confrontation : 158 paquets ; `vendor/` et `marked` reconstitués). **R5
en écart** : les entrées de l'essai contiennent deux dossiers vides de plus, `fermeture/miroir/pool/main/g/golang-1.24` et
`golang-defaults` (`deb-go.sh prealables` retirait les 4 fichiers Go, pas leurs dossiers). Mesuré à la main : aucun autre écart,
liste des fichiers et de leurs sha256 identique des deux côtés (`b43c7466…`). `construire-deb` ne compte que les fichiers du pool
(`find … -type f`) et sbuild prend les paquets dans `/w/fermeture` : le deb de l'essai (`7d39e428`) vaut pour les vraies entrées.
Correction : R5 compare fichiers et sha256, et relève les dossiers vides. Passage suivant en `-2`.

## Additif du 2026-11-26T21:24:22Z : preparer tenu au second passage ; prédictions de admission, pipeline, comparaison, provenance

`construction-go-preparer-2.log` : R1 à R5 tenues (fichiers et sha256 égaux à ceux de l'essai ; dossiers vides relevés : 2 dans
l'essai, 0 dans les vraies entrées).

Écrites avant le lancement des étapes ; constantes dans le script (`e47f8719`, `fc29f221`, `517161f1`, `734e2abd`, `7d39e428`).
- **A1-A4 (`admission`, sans accord).** Fermeture publiée = constante ; `construire-deb:07d` = `fc29f221` et `sample-app-deb:07d`
  = `517161f1` dans Zot ; `fc29f221` dans la liste revue ; TriggerTemplate des déclencheurs toujours sur `ed471138` ; les deux
  PipelineRuns absents ; dry-run serveur accepté, rien créé.
- **E1-E4 (`pipeline`, accord nommé).** `s6-07d-deb-1` puis `-2` réussissent ; `preparer` et `publier` en runc, `construire` en
  `kata`, tous sur `sc-build` ; **les deux publient `builds/sample-app-deb@sha256:734e2abd…`**, le digest de l'essai ; Chains signe.
  Durée de sbuild relevée, non prédite (essai : 1 035 s ; banc : 290 s).
- **K1-K3 (`comparaison`).** Une couche, `sample-app_1.0.0-3_amd64.deb`, égal à `7d39e428` ; 158 `Installed-Build-Depends`, 0 ligne
  d'écart avec le verrou de la variante.
- **V1-V5 (`provenance`).** Une enveloppe du premier PipelineRun ; sujet ; source `6391fd43` ; dépendances : fermeture `e47f8719`,
  fermeture applicative `50dc73f7`, packaging `b11c99a9`, image `627a3614`, pipeline `517161f1`, `construire-deb@fc29f221`,
  `preparer-deb@588617b8`, `publier-image@d21931f3` ; `kata` dans la spec signée de `construire-deb` ; clé des tâches refusée.

**Effets prédits hors du script (relevés après, non comparés automatiquement).**
- Le deb en service `60f25f5c` reste celui que visent le scan quotidien et `fraicheur-scan` (cible par digest) : `ScanEnRetard` et
  `ScanBientotRefuse` ne bougent pas. Aucune alerte nouvelle (lecture de `19-observabilite/config/regles/alertes.yml` : aucune règle
  sur les épingles non relevées, la VSA ou un digest neuf).
- KPI : l'exportateur ajoute un sujet `builds/sample-app-deb` au digest `734e2abd` ; `kpi_pins_non_releves` y vaut plus de 0
  jusqu'au relevé reposé sur sc-stockage (accord) ; `kpi_signatures_refusees` reste 0.
- Rien n'est jugé par la porte : la ConfigMap `porte` n'a pas `fc29f221`, et VSA et scan manquent (étapes 7 et 9).

## Additif du 2026-11-26T21:24:38Z : admission

A1 à A4 tenues (`construction-go-admission.log`) : bundles publiés relus, `fc29f221` dans la liste revue, TriggerTemplate sur
`ed471138`, dry-run serveur du PipelineRun accepté, rien créé. Suite : deux PipelineRuns, sur accord nommé.

## Additif du 2026-11-26T21:39:37Z : PipelineRuns, comparaison, provenance, effets relevés

Accord « J'autorise ». **E1 à E4, K1 à K3, V1 à V5 tenues, 0 écart** (`construction-go-pipeline.log`, `-comparaison.log`,
`-provenance.log`, journaux de `construire` `construction-go-pipeline-1-construire.log` et `-2-`).
- `s6-07d-deb-1` (21:25:02Z → 21:32:34Z) et `-2` (21:32:42Z → 21:38:47Z) : `construire` en `kata`, `preparer` et `publier` en runc,
  tous sur `sc-build` ; **les deux publient `builds/sample-app-deb@sha256:734e2abd…`, le digest du pod d'essai** ; Chains signe.
- sbuild : 374 s et 288 s (relevé ; essai 1 035 s, banc 284 à 294 s) : la lenteur de l'essai ne se reproduit pas, cause non lue.
- Deb des deux artefacts : `7d39e428…`, celui de l'essai ; 158 `Installed-Build-Depends`, 0 écart avec le verrou de la variante.
- Provenance : 4 enveloppes valides (deux par passage), une du premier PipelineRun ; source `6391fd43`, fermeture `e47f8719`,
  fermeture applicative `50dc73f7`, packaging `b11c99a9`, image `627a3614`, pipeline `517161f1`, `construire-deb@fc29f221`,
  `preparer-deb@588617b8`, `publier-image@d21931f3` ; `kata` dans la spec signée ; clé des tâches refusée.
- **Effets relevés dans Grafana à 21:39:10Z, conformes** : aucune alerte active ; nouveau sujet `builds/sample-app-deb` au digest
  `734e2abd` avec `kpi_pins_non_releves` à 5 (attendu supérieur à 0) ; `kpi_signatures_refusees` à 0 sur ses cinq familles.
