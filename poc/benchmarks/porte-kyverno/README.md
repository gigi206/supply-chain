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
