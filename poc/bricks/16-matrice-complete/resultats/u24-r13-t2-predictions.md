# Brique 16, Ubuntu 24.04, racine Debian 13 : signature et publication, prédictions

Écrit à 2026-12-25T21:01:56Z (`date -u`), à sec : aucune requête au cluster, à Zot ou à une VM, aucune signature. Suite du [banc tenu](u24-r13-t-predictions.md). Modèle : [l'envoi 2 de l'image noble](u24-t2-predictions.md), passé à 0 écart le 25/12.

## Ce que fait l'envoi

| Objet | Source | Étiquette neuve |
|---|---|---|
| tâche `construire-builder` | [`construire-builder.yaml`](../ubuntu2404/racine-debian13/taches/construire-builder.yaml) `64a4cbe5…`, celle du banc | `tekton/tasks/construire-builder:16-u24-r13` |
| pipeline `builder-sbuild` | [`builder-sbuild.yaml`](../ubuntu2404/racine-debian13/pipelines/builder-sbuild.yaml), 826 lignes, `9552a845…` | `tekton/pipelines/builder-sbuild:16-u24-r13` |

**Deux signatures et quatre poussées**, contre quatre et huit pour l'image noble : les quatre autres tâches sont déjà signées et publiées. Aucune étiquette existante n'est déplacée. Aucun PipelineRun : c'est B.

## Pipeline, écrite à sec

| Tâche | Bundle | Source |
|---|---|---|
| `prefetch` (trixie) | `prefetch-deb@0af5fd86…` | celle de Debian 12, en service |
| `prefetch-noble`, après `prefetch` | `prefetch-deb@18d7f11a…` | `16-u24` ; **nom imposé** par la politique du port 443 ; sous-chemin `noble` |
| `preparer` | `preparer-builder@a4ec4cde…` | `16-u24`, Go et Node |
| `construire` | **provisoire** : `3a3c57c4…`, remplacé à la signature | tâche fusionnée, 14 paramètres |
| `publier` | `publier-image@d21931f3…` | inchangée ; image `builds/builders/sbuild-ubuntu2404` |

[`u24-r13-pipeline.py`](../u24-r13-pipeline.py) la compare aux tâches et aux pods joués par le banc : paramètres à l'octet, sous-chemins, lecture seule, montages, volumes, image, contexte de sécurité, ressources. [53 contrôles, 0 écart](u24-r13-pipeline.log) ; trois copies altérées sont vues.

**Erreur trouvée par ce contrôle, corrigée** : la première écriture reprenait la liste noble de l'ancienne image (205 paquets, dont `sbuild` 0.85.7) au lieu des 132 du chroot. Les valeurs viennent désormais toutes du banc.

**Si l'épingle provisoire restait**, B échouerait : la tâche `3a3c57c4…` ne déclare pas le workspace `chroot`. Le script l'exclut avant de signer.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| RP-1 | Sources égales aux sha256 ci-dessus et suivies par git ; comparaison au banc refaite, 0 écart | haute |
| RP-2 | Zot jetable : `construire-builder.signee.yaml` et `builder-sbuild.signee.yaml` de `16-u24` redonnent `3a3c57c4…` et `858edfad…` | haute |
| RP-3 | Deux `create --dry-run=server` admis ; aucun objet créé dans `builds` | haute |
| RP-4 | Avant : `16-u24-r13` absente des deux dépôts ; les quatre épingles non provisoires servies par Zot | haute ; moyenne pour `publier-image` et `0af5fd86…`, non relues depuis le rejeu |
| RP-5 | Deux signatures acceptées par la clé publique ; copies altérées refusées ; contenu signé égal à la source | haute |
| RP-6 | Une seule épingle change dans la pipeline, celle de `construire` | haute |
| RP-7 | Quatre poussées aux digests prédits par le Zot jetable ; arrêt fermé sinon | haute |
| RP-8 | Après : `16-u24-r13` en place ; `16-u24`, `16-d12`, `16` et `07d` inchangées ; catalogue sans dépôt nouveau ni disparu | haute |
| RP-9 | Poussées visibles dans l'audit de Zot par Grafana | haute |

Les digests des deux bundles neufs ne se prédisent pas ici : ils dépendent de la signature. Le script les calcule dans un Zot jetable **avant** la poussée.

## Arrêt et prix d'un défaut

- Toute mesure en écart arrête avant la poussée qui suit.
- Un arrêt entre les deux publications laisse un bundle que rien ne référence. Zot n'a pas de `delete` : il reste.
- Une signature faite est reprise, jamais refaite. Une poussée de plus est une nouvelle question.
- Un défaut vu à B coûterait une étiquette neuve, au plus deux signatures et quatre poussées.

## Jugé à B, pas ici

- La tâche sous Tekton : substitutions, montages, workspace `chroot` ; la provenance de Chains.
- Manifeste attendu : **`c04cb4aeb217d0b24e8ce8d6ad07679607f23be2ecec80f04fe0d2ee41a8be6a`**, vu une fois en pod.
- Volume de 3 Gi et Kata pour `construire`, à poser dans le PipelineRun. Descellement d'OpenBao.

## Accord demandé

- **VM** : `sc-stockage` et `sc-confiance` par `virsh`, démarrées puis arrêtées ; une VM trouvée allumée le reste. **Après l'autre session**, qui les utilise ce soir. Ni `sc-build`, ni ssh. Seuils : mémoire définie des deux VM plus 8 500 Mo, 15 Go sur `/home`.
- **Cluster** : lectures et deux `--dry-run=server`. Rien de créé.
- **Deux signatures** par la clé des tâches (`tkn task sign`, `tkn pipeline sign`).
- **Quatre poussées** dans Zot par `poc-ecriture`, étiquette `16-u24-r13`, deux par dépôt. Lectures anonymes de Zot ; Grafana par le compte auditeur.
- Script écrit, commité et relu avant le lancement ; un commit local par étape. Aucune poussée git.
- **Reprises non comprises.**
