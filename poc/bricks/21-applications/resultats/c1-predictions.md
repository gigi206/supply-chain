# Étape C, premier envoi : prefetch de caddy et pods d'essai (prédictions)

Écrites le 2026-12-29T21:07:59Z, avant la question au propriétaire et avant le script. Rien de cet envoi ne signe les deux tâches neuves.

## Ce que l'envoi fait

1. Prévenir l'autre session, allumer les trois VM, relancer Alloy, desceller OpenBao.
2. Signer la pipeline `prefetch-caddy` (ses deux tâches sont déjà signées) et la publier dans Zot sous l'étiquette `21`.
3. Lancer un PipelineRun de prefetch. Le pod lit les sources dans Forgejo et télécharge les modules Go ; il écrit `builds/fermetures/caddy`.
4. Jouer les deux tâches neuves dans deux pods d'essai reliés par un volume temporaire, avec leurs labels, donc leurs règles de réseau. L'image d'essai n'est pas publiée.
5. Lire Grafana, supprimer les deux pods et leur volume, éteindre les VM.

## Attendus

| N° | Attendu | Confiance |
|---|---|---|
| C1-1 | Le prefetch réussit avec l'image actuelle (Go 1.26.10 pour `go 1.26.0`) | haute |
| C1-2 | La fermeture contient les mêmes modules que celle de l'hôte, sha256 par sha256 | haute |
| C1-3 | Son digest dans Zot n'est pas prédit : l'emballage de la plateforme n'a pas été joué sur l'hôte | sans objet |
| C1-4 | Provenance du prefetch signée par Chains et horodatée | haute |
| C1-5 | `preparer-entrees` accepte v2.11.9 sur le commit `0d98caea` | haute |
| C1-6 | `construire-image` réussit avec 4 Gio de tmpfs et 6 Gio de mémoire, sans arrêt faute de mémoire | moyenne |
| C1-7 | Image `df740531`, celle de l'hôte, malgré BuildKit v0.34.1 | moyenne |
| C1-8 | Si C1-7 échoue, le binaire `dbc6eaec` reste identique | haute |
| C1-9 | Aucune sortie réseau du pod de construction | haute |

**Arrêts** : C1-1, C1-5 ou C1-6 en échec arrêtent l'envoi ; je corrige à sec avant toute signature. C1-7 en écart se note et s'explique avant la signature.

## Compléments

Ajoutés après l'accord (« Oui », 2026-12-29T21:42:09Z) et avant tout passage dans le cluster. Script : [`caddy-plateforme.sh`](../caddy-plateforme.sh).

- Les pods jouent les scripts des tâches tels quels, derrière une enveloppe qui affiche les résultats. Celle de la construction relève aussi la mémoire de l'invité, essaie de joindre Zot (échec attendu), puis attend que l'image soit copiée sur l'hôte.
- Version `v2.11.9` attendue dans le SBOM de l'image ramenée (confiance haute).
- Écart avec Tekton : les deux étapes de `preparer-entrees` sont un conteneur d'initialisation puis un conteneur ; l'ordre est le même.

## Passage 3 de l'essai

Écrit le 2026-12-29T22:09:12Z. Passage 1 : arrêté au dry-run, limites absentes du pod, rien créé. **Passage 2 : C1-6 non tenu**, « no space left on device ». Kata ignore la taille déclarée du dossier en mémoire et donne la moitié de la mémoire de l'invité (2988 Mo). Mon banc de l'hôte montait 4096 Mo d'office et ne pouvait pas le voir.

Remède : la tâche redonne au dossier ses 4 Gio, puis relit la taille ; mémoire inchangée. Essayé dans le pod du passage 2 (4096 Mo relus). Attendus du passage 3 : C1-6, C1-7 et C1-8 tenus, aucun arrêt faute de mémoire (confiance moyenne).
