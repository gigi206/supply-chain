# Fin de l'étape C : la vraie provenance de caddy face aux règles de la porte (prédictions)

Écrites le 2026-12-29T22:49:56Z, avant le script. Hôte seul, sans interface réseau : ni VM, ni Zot, ni signature.

**Entrées réelles** : les deux provenances de l'image `builds/caddy@df740531` et celles de sa fermeture `175d4bc4`, telles que Chains les a signées et que l'étape `construire` et le prefetch les ont vérifiées. Le banc du choix 2 jugeait une provenance de `sample-app` renommée.

**Limites** : règles seules. Ni `ec validate image`, ni signatures, ni scan, ni rejeu.

| N° | Cas | Attendu | Confiance |
|---|---|---|---|
| P-0 | Témoin : provenance réelle de `sample-app`, liste du dépôt | aucun refus | haute |
| P-1 | caddy, liste revue du dépôt | `trusted_task.trusted`, pour `preparer-entrees` et `construire-image` seulement (prédiction C2-6) | haute |
| P-2 | caddy, liste étendue des deux empreintes | aucun refus | moyenne : première provenance réelle d'une autre application |
| P-3 | caddy, liste étendue de `construire-image` seule | `trusted_task.trusted`, pour `preparer-entrees` | haute |
| P-4 | P-2, source attendue `sample-app` | `slsa_source_correlated.expected_source_code_reference` | haute |
| P-5 | P-2, autre commit attendu | même refus | haute |
| P-6 | P-2, sans Kata sur la construction | `porte.construction_kata` | haute |
| P-7 | `sample-app`, liste étendue | aucun refus | haute |

La liste étendue n'existe que dans le dossier du banc. L'inscription reste une décision du propriétaire.
