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

*Additif après relecture du conseiller* : « sans clé » n'est lu que pour le SBOM (ligne 63) ; pour les images, seule la ligne 18 (« signed using cosign ») est lue. Une lecture entière de `installation/verify.md` fermerait P3 et P4 ; c'est une requête externe, à rattacher à l'accord de téléchargement et de vérification.

**P1 et P3 comptent le plus** : P1 pour la sûreté de la version à installer, P3 pour la façon de la vérifier, comme la règle du propriétaire le demande pour tout binaire ou image téléchargé.

## Résultats (passage du 03/12/2026, 21:14:41Z à 21:15:18Z)

Les journaux portent le nom des étapes, pas celui annoncé dans le tableau (`j3-tetragon.log`) : [`j3-avis.log`](j3-avis.log) et [`j3-docs.log`](j3-docs.log). Le passage s'est fait d'un trait, sans reprise ni complément, sous le compte GitHub du propriétaire, à l'étiquette v1.8.0 (commit `a5a667837d4b`). Aucune adresse électronique n'a été masquée (0 occurrence). Les URL restantes sont celles d'organisations : Sigstore, GitHub Actions, Chainguard. Le cache est effacé.

| # | Tenue ? | Mesure |
|---|---|---|
| P1 | **Tenue** | 3 avis. Plages touchées, telles que publiées : « < v1.7.0 », « <= v1.7.0 » et « < v1.7.1 ». Versions corrigées : v1.7.0 et v1.7.1. Aucun ne touche v1.8.0 |
| P2 | **Tenue** | `GHSA-6qqg-3qf7-p3v5` (CVE-2026-65960), gravité « high », publié le 27/07 : API d'administration gRPC sans authentification, joignable depuis les pods en `hostNetwork`. Corrigé en v1.7.0. Les deux autres avis sont « low » |
| P3 | **Tenue en partie** | `installation/verify.md` : « Since version 0.8.4, all Tetragon container images are signed using cosign ». La seule commande lue en entier est celle du SBOM (ligne 63) : signature sans clé, `--certificate-github-workflow-repository cilium/tetragon`, émetteur OIDC de GitHub Actions. **Les arguments de la commande de vérification des images (lignes 23 à 30) ne sont pas lus**, car ils ne citent aucun motif |
| P4 | **Tenue, sur le motif cherché** | Le motif exigeait « helm » et une signature ou une vérification sur la même ligne ; le mot « chart » n'y était pas. Aucune ligne ainsi retenue ne décrit la vérification d'une signature du chart. Les 2 lignes retenues parlent de gRPC et de mTLS. La documentation du chart n'est pas lue au-delà de ce motif |
| P5 | **Tenue (SBOM seulement)** | Toutes les images ont un SBOM signé depuis la 0.8.4 (`cosign download sbom`). **Aucune ligne ne cite de provenance, SLSA ni in-toto** |

*Lectures de la session* :

- La v1.8.0 n'est touchée par aucun avis publié.
- L'avis « high » (lecture de son seul résumé : description et correctif non lus) rappelle que l'API gRPC de Tetragon ne doit pas être joignable depuis un pod en `hostNetwork`. Cela vaudrait pour un agent posé dans l'invité Kata, où le build est root.
- Le chart n'est pas lu au-delà du motif. S'il n'a pas de signature, le vérifier demanderait une autre voie, par exemple une empreinte épinglée, comme pour le chart de kata-deploy à la 08.
