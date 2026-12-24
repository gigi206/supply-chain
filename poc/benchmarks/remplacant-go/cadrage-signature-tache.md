# Signature de la tâche prefetch-gomod par closure : cadrage (2026-12-23T23:39:26Z)

## Ce qu'on signe

**La tâche, pas l'image.** Dans cette plateforme, aucune image d'outils n'est signée (README de la 08, l. 487, 1746 et 1809). La confiance passe par la tâche Tekton signée, qui épingle l'image par son digest, puis par son bundle inscrit dans la
liste revue de la porte. « Signer l'image », écrit jusqu'ici dans ce dossier, veut donc dire : signer `prefetch-gomod`, qui épingle `92150d07…`.

Condition remplie : tri des avis validé par le propriétaire ([cadrage-tri-avis.md](cadrage-tri-avis.md)) et pod d'essai réussi ([cadrage-pod-closure.md](cadrage-pod-closure.md)).

## Un seul geste à l'accord

`tkn task sign` sur l'hôte, avec la clé des tâches, et le fichier signé versionné sous `pod/`. **Hors de cet accord** : bundle dans Zot, liste revue, cluster, mise en service. Hermeto reste en service (ADR 0009).

## Relevé avant la répétition

- La porte (`porte.rego`, `_prefetch` et `_forme`) ne demande à cette tâche que son nom et le résultat `CHAINS-GIT_URL`. Elle ne regarde pas l'image.
- `preparer-deb` et `preparer-rpm` ne lisent de la fermeture que `deps/gomod` et `deps/npm`.

## Prédictions, avant la répétition (clés jetables, ni cluster ni Zot réel)

| N° | Prédiction |
|---|---|
| **S-1** | Les deux `prefetch-gomod` en service sont acceptées par la clé publique des tâches, et refusées par une clé jetable |
| **S-2** | La tâche signée par la clé jetable a est acceptée par a, refusée par b et par la clé des tâches ; hors ligne de signature, elle est la même sous a et b |
| **S-3** | Un caractère changé dans le digest de l'image ou dans le script : signature refusée |
| **S-4** | Script, image, variables, montages et contexte de sécurité égaux à ceux du pod joué le 23/12 (`script-0` : `ea4bdd85…`) |
| **S-5** | Dans un Zot jetable, les bundles des deux versions en service retrouvent leur digest de la liste revue (`5e7e5662…`, `170bef53…`) |

## Verdicts de la répétition (2026-12-23T23:39:48Z)

**S-1 à S-5 tenues** ; journal : [resultats/signature-tache-repetition.txt](resultats/signature-tache-repetition.txt). Une première répétition, avant d'épingler les empreintes, avait donné les mêmes. La clé des tâches n'a pas été lue ; sans accord, `signer` s'arrête.

**Objet de l'accord**
- rendu : `e5bd8b0804d63a6cc3477ec2137a565637924d4b39fa1a45f063d4ad085df9cd`
- signée, hors ligne de signature : `ee9ed04c04b3779bbcbf2c5fa6565f5f64911a76e08a72887a5041bf732f69ea`

**Non montré** : l'admission de la tâche signée par le cluster, la relecture de l'image dans Zot (à faire au prochain allumage, que le bundle exigera), une exécution par Tekton. Le digest du bundle ne se connaît qu'après la vraie signature.

**Ce qui obligerait à signer de nouveau** : tout changement du script ou de l'image, dont la montée d'openssl.

## Signature réelle (2026-12-24T09:01:24Z)

**Tâche signée avec la clé des tâches**, sur l'accord du propriétaire : « 1 », en réponse à la question « Est-ce que je signe la tâche `prefetch-gomod` avec la clé des tâches ? », choix 1 « Signer la tâche (Reco.) ».
- Journal : [resultats/signature-tache-reelle.txt](resultats/signature-tache-reelle.txt), 27 contrôles, 0 écart ; les deux empreintes de l'accord sont retrouvées. Le journal écrit « 1 (Signer la tâche) » : la parenthèse est une glose de la session, le mot du propriétaire est « 1 ».
- Fichier : [pod/prefetch-gomod.closure.signee.yaml](pod/prefetch-gomod.closure.signee.yaml), sha256 `c49294526e6a086c860320431cdda40a07840481c3e39abbf9b658206760456e` ; relu à part, accepté par `taches.pub`.
- Bundle prévu : `sha256:fc02f34e5c76131c124e5a9e9eeca6a3cbe400c4ec4bc26b2ec1a541f874dcd7`, calculé dans un Zot jetable avec `TZ=Europe/Paris`. **Il n'est ni publié ni inscrit dans la liste revue.**
- Toujours pas montré : admission par le cluster, image relue dans Zot, exécution par Tekton. Hermeto reste en service.

**Suite, non décidée** : `publier-fermeture` en service publierait aussi `bom.spdx.json` et `closure.json`, et n'écarterait que `bom.json`. Elle demande une variante, un second pod, puis sa propre signature. *(Corrigé le 2026-12-24T09:07:27Z : la version 2, déjà signée le 26/11, publie tout et convient ; seule une garde contre les refus demanderait une signature : [cadrage-publier-fermeture.md](cadrage-publier-fermeture.md).)*
