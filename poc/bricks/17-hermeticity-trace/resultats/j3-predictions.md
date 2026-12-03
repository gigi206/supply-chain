# Brique 17, J3 : prédictions (écrites avant la question)

Objet : avant toute installation de Tetragon, lire ses avis de sécurité, et ce que sa documentation dit de la vérification de ses images et de son chart. J1 a compté 3 avis publiés en un an, sans les lire. Les signatures des images et du chart n'ont pas été lues (écart de J1).

Accord : « Lance J3 (Recommandé) », réponse du propriétaire à 2026-12-03T21:14:07Z. Prédictions écrites et commitées avant la question, inchangées ; script [`j3-releve.sh`](../j3-releve.sh) écrit après l'accord et commité avant le passage. Avant l'accord, J3 attendait un accord nommé. Il sortirait vers un seul hôte, `api.github.com`. **`gh` sert les identifiants enregistrés du propriétaire** (trousseau) : les requêtes partiraient sous son compte GitHub, sans `GITHUB_TOKEN` dans l'environnement. J3 lit des textes : les avis et la documentation à l'étiquette v1.8.0. Il ne télécharge ni image, ni chart, et ne vérifie aucune signature. Cette vérification joindrait les registres et Sigstore : elle reviendra à l'étape d'installation, avec son propre accord. Le script serait écrit après l'accord et commité avant le passage.

| # | Prédiction | Confiance | Ce qui la tranche |
|---|---|---|---|
| P1 | Aucun des avis publiés ne touche la v1.8.0 (version corrigée inférieure ou égale à v1.8.0, ou aucune version vulnérable ≥ v1.8.0) | moyenne | `j3-tetragon.log` |
| P2 | Au moins un avis est de gravité « high » ou plus | basse | `j3-tetragon.log` |
| P3 | La documentation à v1.8.0 décrit une vérification des images par cosign (signature sans clé, identité de workflow GitHub) | moyenne | `j3-tetragon.log` |
| P4 | Elle ne décrit pas de vérification de signature du chart Helm | moyenne | `j3-tetragon.log` |
| P5 | Elle cite un SBOM ou une provenance (SLSA, in-toto) attachés aux images | basse | `j3-tetragon.log` |

**P1 et P3 comptent le plus** : P1 pour la sûreté de la version à installer, P3 pour la façon de la vérifier, comme la règle du propriétaire le demande pour tout binaire ou image téléchargé.
