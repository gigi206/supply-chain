# Étape 6, deuxième partie : fermeture deb à 158 paquets, prédictions (2026-11-26T21:06:07Z)

Écrites avant tout lancement de [`fermeture-go.sh`](../fermeture-go.sh), et commitées avant lui. Gabarit de la 06 inchangé,
tâches de la liste revue inchangées (`prefetch-deb@4dac0609`, `publier-fermeture@7fa92ad3`) ; seule la liste change. Le cache de
s4b est lu sans y écrire.

Accords nommés, un par geste : signature de la pipeline (`signer`) ; bundle dans le vrai Zot (`bundle`) ; deux PipelineRuns
(`pipeline` : pods, téléchargement des 158 paquets depuis snapshot.debian.org par `prefetch-deb`, écriture de la fermeture dans
`builds/fermetures/sample-app-deb` par `publier-fermeture`, signatures de Chains). `prealables` et `provenance` ne font que lire.

## prealables (hôte, Zot jetable 127.0.0.1:5079, lecture anonyme du vrai Zot)

- **F1.** La liste de HEAD est celle du cache de s4b (162 lignes) ; celle de la variante a 158 lignes : exactement les 4 `.deb`
  Go en moins, rien d'ajouté.
- **F2.** Témoin de la 06 : rendu avec la liste de HEAD identique octet pour octet au rendu du cache ; signature du cache vérifiée
  par la clé publique ; contenu signé égal au rendu (normalisation de `pipeline-go.sh`) ; copie altérée (sha256 d'une ligne de la
  liste) refusée ; bundle `bb18243b` reproduit dans le Zot jetable.
- **F3.** Rendu 07d contre rendu 06 : 4 lignes retirées (les 4 lignes Go de la liste), aucune ajoutée.
- **F4.** Fermeture en service `bb7599a2` tirée par digest (167 fichiers, 162 `.deb`) et repoussée en layout local par la commande
  de `publier-fermeture` : **`bb7599a2` reproduit** (même commande dans la tâche, oras de l'image d'outils ; si le témoin échoue,
  la prédiction de la fermeture n'est pas faite et je m'arrête). Sans les 4 paquets Go : 163 fichiers, 158 `.deb`, pool égal à la
  liste ; deux layouts, même digest : la **FERMETURE PRÉDITE**. Elle suppose que `prefetch-deb` écrit le même InRelease, les mêmes
  index et les mêmes copies `by-hash` qu'en 06, ce que fixe l'instantané.

## signer (accord), bundle (accord)

- **S1-S4.** Signée une seule fois (reprise d'une signature existante, jamais refaite) ; vérifiée ; contenu signé égal au rendu ;
  copie altérée refusée ; deux poussées dans le Zot jetable, même digest : le **BUNDLE PRÉDIT** ; signature versionnée
  `fermetures/prefetch-deb-sample-app.signee.yaml` dans la 07d.
- **Risque.** tkn pourrait réécrire un autre champ que les `description: ""` des résultats : S2 s'arrêterait, la normalisation
  serait corrigée à sec, la signature reprise.
- **B1-B2.** Signature versionnée vérifiée et égale au rendu ; deux poussées sous `tekton/pipelines/prefetch-deb-sample-app:07d`,
  digest égal au BUNDLE PRÉDIT.

## pipeline (accord), provenance (lecture)

- **P1.** `s6-07d-fermeture-1` puis `-2` réussissent, en runc sur `sc-build` (podTemplate de s4b.sh).
- **P2.** Les deux publient la FERMETURE PRÉDITE.
- **P3.** Chains signe les deux.
- **V1-V4.** Provenance du premier vérifiée par cosign (clé de Chains), une enveloppe de ce PipelineRun ; sujet = la fermeture ;
  `resolvedDependencies` contient les deux bundles de tâches, le bundle de la pipeline et l'InRelease `0584fba3` ; la clé des
  tâches est refusée.

**Risques**
- snapshot.debian.org en panne : échec sans publication.
- La fermeture `bb7599a2` en service et la pipeline `bb18243b` restent dans Zot et ne sont pas touchées ; rien n'est supprimé (pas
  de droit de suppression).

## Additif du 2026-11-26T21:06:29Z : prealables

F1 à F4 tenues (`fermeture-go-prealables.log`, 0 KO). Liste : 158 lignes, 144 073 816 octets (06 : 193 978 008). Témoins : rendu,
signature et bundle `bb18243b` de la 06 ; fermeture `bb7599a2` repoussée à l'identique depuis l'hôte. **FERMETURE PRÉDITE :
`builds/fermetures/sample-app-deb@sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7`.** Suite : signature
de la pipeline, sur accord nommé.

## Additif du 2026-11-26T21:07:15Z : signer

S1 à S4 tenues (`fermeture-go-signer.log`, accord « J'autorise ») : signée une fois à 21:07:03Z ; aucune réécriture de tkn hors
normalisation (le risque nommé ne s'est pas réalisé). Signature versionnée `fermetures/prefetch-deb-sample-app.signee.yaml`
(`1e02bc0b…`). **BUNDLE PRÉDIT : `tekton/pipelines/prefetch-deb-sample-app@sha256:83169ee012df81be880fbd82437f57362c5689b00cd515f2cbcf7fd0ae4580bd`.**

## Additif du 2026-11-26T21:07:53Z : bundle

B1 et B2 tenues (`fermeture-go-bundle.log`, accord « J'autorise ») : `tekton/pipelines/prefetch-deb-sample-app@sha256:83169ee0…`
sous `:07d`, deux poussées, égal au BUNDLE PRÉDIT. Suite : deux PipelineRuns, sur accord nommé.

## Additif du 2026-11-26T21:10:19Z : PipelineRuns et provenance

Accord « J'autorise ». P1 à P3 tenues (`fermeture-go-pipeline.log`) : `s6-07d-fermeture-1` (21:08:19Z → 21:08:58Z) et `-2`
(21:09:05Z → 21:09:35Z) réussis en runc sur `sc-build` ; 158 paquets, 144 073 816 octets, téléchargés en 21 et 14 s ; les deux
publient **`builds/fermetures/sample-app-deb@sha256:e47f8719…`, la fermeture prédite** (163 couches) ; Chains signe les deux.
La ligne `can't open bom.json` de `publier-fermeture` figure déjà dans le journal de la 06 (`s4b-deb-1-publier.log`) : prefetch-deb
n'écrit pas de SBOM. V1 à V4 tenues (`fermeture-go-provenance.log`) : 4 enveloppes valides sur la fermeture (deux par passage),
une du premier PipelineRun ; sujet, bundles de la pipeline et des deux tâches, InRelease `0584fba3` ; la clé des tâches est refusée.
**0 écart sur la deuxième partie.**
