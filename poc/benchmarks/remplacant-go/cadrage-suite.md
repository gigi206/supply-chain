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

## Verdicts (écrits le 2026-12-25T20:16:33Z)

Journal : [resultats/suite-a-sec.txt](resultats/suite-a-sec.txt), 49 contrôles, 0 écart, le 25/12 de 20:15:23Z à 20:16:05Z. Script : [banc/suite_closure.sh](banc/suite_closure.sh). Rien n'a été signé avec la clé de la plateforme, ni écrit dans Zot ou dans la liste revue ; VM éteintes.

| N° | Mesuré | Verdict |
|---|---|---|
| SU-1 | Fermeture applicative, dépôt de publication et signature absente : rien d'autre ne change, en deb et en rpm | **tenue** |
| SU-2 | Clé jetable acceptée, autre clé et clé de la plateforme refusées, copie altérée refusée, même digest de bundle sur deux poussées ; PipelineRuns admis par digest, refusés par tag | **tenue** |
| SU-3 | Le correctif s'applique sur `fb90ad79` ; deux références ajoutées, aucune retirée ; 39 tests de la porte sur 39 | **tenue** |
| SU-4 | deb : avec la liste corrigée, closure et Hermeto ont le même refus, `image_signature` ; sans elle, closure est refusée en plus sur `fermeture_plateforme` | **tenue au second passage** |
| SU-5 | Image : mêmes résultats | **tenue au second passage** |
| SU-6 | Image de build `8c11e856…` réassemblée ; avec Hermeto, puis deux fois avec closure : `f5e6bcb0…`, l'image en service, au bit près | **tenue** |
| SU-7 | Trois zips altérés, trois échecs : `zip: checksum error`, `flate: corrupt input`, `SECURITY ERROR` | **refus tenus, un message démenti** |

**Corrigé après la mesure**
- **SU-1** : l'attendu du banc était mal tronqué ; le digest est maintenant comparé en entier.
- **SU-4 et SU-5** : au premier passage, `image_signature` ne sortait pas. L'entrée du banc n'avait pas de champ `image`, et la règle ne se déclenche pas sur un champ indéfini. L'entrée porte maintenant `image: {}`. Témoins ajoutés : avec une signature, « aucun refus » ; avec une liste vide, Hermeto est refusé aussi.
- **SU-6** : premier passage sans valeur, `crane` refusait le nom du dépôt jetable.
- **SU-7** : l'octet changé tombait dans le flux compressé, d'où `flate: corrupt input`. L'altération de T12 (octet du milieu du fichier) a été ajoutée ; elle donne le message prédit.

**Limites**
- **`trusted_task` n'est pas jugée** : cette règle de Conforma lit les bundles dans Zot, éteint. Seul `porte.rego` l'est, sur de vraies provenances dont la fermeture a été remplacée.
- **La signature des fermetures n'est pas revérifiée ici** : la réponse de `verify_attestation` est fournie par le banc.
- BuildKit 0.25.2 de nixpkgs, sans root, sur l'hôte, pas celui de la tâche sous Kata.
- `web/dist` vient de la brique 03. La partie npm de la fermeture ne sert donc pas à construire l'image.
- Un seul projet.

**Précisé après relecture (2026-12-25T20:18:45Z)**
- **Journal** : ses en-têtes citent `026657fe`, le commit des prédictions. Le script joué n'était pas encore commité ; c'est celui de `2cebeb19`, sha256 `9f1d48eb…`.
- **SU-2 ne montre pas que le run partirait** : le PipelineRun est fabriqué par le banc, avec 2 Gio pour les deux formats (le deb en prend 1 en service). Seule sa forme est admise par les règles du dépôt, égales à celles de la branche principale. Le script de cluster partira du déclencheur en service pour le deb et passera par `--dry-run=server`.
- **Premier essai de la porte bloqué** : il jugeait aussi `trusted_task` et n'a pas rendu en 115 s. Cause déduite du code (`ec.oci.image_manifests` vers Zot éteint) ; aucune connexion n'a été observée.
- **Avertissements non jugés** : le banc ne lit que les refus. Lu dans la bibliothèque : une référence qui n'est pas la première n'avertit que si elle porte `expires_on`, et la liste n'en contient aucun.
- **Effet des deux dépôts d'essai, lu dans le code** : l'horodatage parcourt tout `builds` (`PREFIXES`) et prendra leurs attestations. Les KPI de la brique 20 ne comptent que `sample-app`, `sample-app-deb` et `sample-app-rpm`. Les alertes Grafana restent à lire avant l'essai.

## Essai suivant : ce qu'il demanderait

Chaque point demande l'accord du propriétaire.

1. **Signer** les deux pipelines avec la clé des tâches, puis publier leurs deux bundles dans Zot.
2. **Allumer** les VM, après accord avec la session de la brique 16, et **desceller OpenBao** pour que Chains signe.
3. **Jouer** un run deb et un run rpm, qui publient dans `builds/essai-closure-deb` et `builds/essai-closure-rpm`. Ces deux dépôts restent dans Zot.
4. **Juger depuis l'hôte**, avec une copie corrigée de la liste : la liste en service n'est pas touchée. `trusted_task` serait alors jugée aussi.

À préparer avant : le script de cluster, et la mesure du disque de `sc-build` (6,2 Gio libres le 25/12 au soir).

**Séparé** : appliquer `suite/taches-closure.patch`. La porte accepterait alors closure pour **toute** fermeture applicative. Cela ne met pas closure en service : les pipelines en service citent toujours les fermetures de Hermeto.

**Additif du 2026-12-28T16:55:02Z** : le correctif de la liste a été refait pour la tâche du 27/12. `6a97118d…` y remplace `fc02f34e…`. Voir [cadrage-mise-en-service.md](cadrage-mise-en-service.md).

**Additif du 2026-12-28T20:05:42Z** : correctif appliqué au dépôt (`4d10f2b7`, « Oui »), pas au cluster. Voir [cadrage-mise-en-service.md](cadrage-mise-en-service.md), dernière section.
