# Étape C, second envoi : signature des deux tâches et construction de caddy (prédictions)

Écrites le 2026-12-29T22:21:32Z, avant la question au propriétaire et avant le script.

## Ce que l'envoi fait

1. Prévenir l'autre session, allumer les trois VM, relancer Alloy, desceller OpenBao, recréer les pods de la TSA et de Chains (ils ne redémarrent pas seuls après un descellement).
2. Signer `preparer-entrees` et `construire-image` de caddy, puis la pipeline `caddy`, avec la clé des tâches ; publier les trois dans Zot sous l'étiquette `21`.
3. Lancer un PipelineRun : l'image est écrite dans `builds/caddy`, signée par Chains et horodatée.
4. Lire Grafana, éteindre les VM.

**Hors de cet envoi** : l'inscription des deux tâches dans la liste revue de la porte. La construction n'en a pas besoin. C'est un choix à part, avec un effet connu : la porte ne distingue pas les recettes approuvées entre applications.

## Attendus

| N° | Attendu | Confiance |
|---|---|---|
| C2-1 | Fichiers signés égaux à ceux essayés en pod (`b6aaa016`, `7dc649bf`), signature exceptée | haute |
| C2-2 | Étiquette `21` absente avant, les autres étiquettes des deux tâches inchangées après | haute |
| C2-3 | PipelineRun réussi ; le pod de construction porte `runtimeClassName: kata` | haute |
| C2-4 | Image publiée `df740531` | haute |
| C2-5 | Provenance signée et horodatée : commit `0d98caea`, fermeture `175d4bc4`, image de build `8c11e856`, trois tâches par digest | haute |
| C2-6 | La porte refuserait aujourd'hui cette image : tâches absentes de la liste revue (non joué dans cet envoi) | haute |

**Arrêts** : C2-1 en écart arrête avant toute signature. Un échec de C2-3 se corrige à sec ; une tâche modifiée repasse en pod d'essai.
