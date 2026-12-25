# closure : publier avec sa fermeture, préparation à sec

Ouvert le 2026-12-25T20:09:13Z, VM éteintes. Suite de [cadrage-consommateurs.md](cadrage-consommateurs.md) : le deb et le rpm sortent identiques dans le cluster, mais rien n'a été publié ni jugé par la porte. Accord du propriétaire : « Préparer à sec ».

**Hors de cet accord** : signer, allumer les VM, écrire dans Zot, modifier la liste revue ou la branche principale.

## Ce qui est livré

1. **Deux pipelines d'essai**, `suite/sample-app-deb.closure.yaml` et `suite/sample-app-rpm.closure.yaml`, non signées. Elles sont tirées des pipelines signées de la branche principale, avec deux valeurs changées : la fermeture applicative et le dépôt de publication.
2. **Un correctif de la liste revue**, `suite/taches-closure.patch`, **non appliqué**. L'appliquer, c'est approuver les deux tâches : décision du propriétaire, sur la branche principale.
3. **La mesure de la voie image** (brique 08) avec l'image de build et le Dockerfile du service.

## Lu avant d'écrire (pas des prédictions)

- **Dépôt de publication à part** : le deb sortirait au digest en service, `17cc214b…`. Publié dans `builds/sample-app-deb`, il recevrait de Chains une seconde provenance, qui cite closure, sur l'artefact en service. La porte pourrait alors le refuser. Les essais publient donc dans `builds/essai-closure-deb` et `builds/essai-closure-rpm` : le compte `poc-images` peut y créer par digest, `publier-image` accepte tout `builds/`, et le relevé de la brique 20 ne les classe pas « produit ». L'horodatage, qui parcourt `builds/`, traitera aussi ces enveloppes.
- **Ordre dans la liste** : `preuves.sh` lit la première référence d'une tâche comme celle en service. Les deux digests de closure viennent donc après les références existantes.
- **La porte se joue depuis l'hôte** avec une copie de la liste, contre les vraies attestations de Zot (`s4d2.sh`, `bascule.sh`). Un essai complet ne demande donc pas de changer la liste en service.
- **Fermeture de Hermeto gardée ici** : `relu-fermeture` a le digest `0ab5a507…`, celle poussée depuis l'hôte en J7. Ce n'est ni celle de l'image en service (`74c265e7…`) ni celle du deb (`50dc73f7…`), absentes de l'hôte. Elle sert de témoin par son contenu, contrôlé par `go.sum`.
- **web/dist** : la copie de `08/travail/voie-d` redonne le digest du service, `47f72275…`.

## Prédictions

| N° | Prédiction | Démentie par |
|---|---|---|
| **SU-1** | Chaque pipeline diffère de la pipeline signée par deux valeurs, et par l'absence de signature | une autre différence |
| **SU-2** | Répétition avec une clé jetable et un Zot jetable : signature acceptée par cette clé, refusée par la clé de la plateforme ; copie altérée refusée ; deux poussées, même digest. Les PipelineRuns rendus sont admis par les règles Kyverno du dépôt, et refusés par tag | un autre résultat |
| **SU-3** | Le correctif s'applique sur la tête de la branche principale. Il ajoute deux références, laisse la première de chaque tâche, et les tests de la porte passent en même nombre qu'avec la liste en service | un conflit, un test en échec |
| **SU-4** | deb réel, **tous** les refus de `porte.rego` : avec la liste corrigée, les mêmes avec closure qu'avec Hermeto, soit `image_signature` seul (l'entrée du banc n'a pas de signature). Sans le correctif, closure est refusée en plus sur `fermeture_plateforme` | un autre code |
| **SU-5** | Même chose pour l'image réelle `f5e6bcb0…` (`FERMETURE_ARTIFACT_INPUTS`), avec la liste en service, sans rien y ajouter pour Hermeto | un autre code |
| **SU-6** | Image de build réassemblée : `8c11e856…` ; Dockerfile extrait de la tâche signée : `d56985c1…`. Avec Hermeto **puis** avec closure, l'image est `f5e6bcb0…`, celle en service | un autre digest |
| **SU-7** | Voie image, fermeture de closure altérée : zip changé d'un octet (`zip: checksum error`) et zip valide au contenu changé (`SECURITY ERROR`), deux échecs | un code 0 |

**Liste de base de SU-4** : la liste en service, plus `prefetch-deb@4dac0609`, car la seule provenance gardée ici pour la fermeture deb date de cette tâche, retirée depuis.

**Limites connues d'avance** : le digest des bundles n'existe qu'après signature ; BuildKit est celui de nixpkgs, sans root sur l'hôte, pas l'image `ace6811c…` sous Kata ; les énoncés jugés sont de vraies provenances dont seule la fermeture est remplacée.
