# Brique 17 : verdict de Tetragon au doc 04

Décision du propriétaire : **« Sain »**, verbatim, réponse reçue à 2026-12-03T20:29:06Z à la question « Quel verdict inscrit-on au doc 04 pour Tetragon (cilium/tetragon) ? Le verdict ne vaut ni téléchargement ni installation ; le chemin critique reste non tranché, comme pour ko. ».

Choix proposés : « À surveiller » (recommandé par la session, après relecture du conseiller), « Sain », « Risqué », « Plus tard ». L'option retenue, telle qu'affichée : « Tu juges les critères non établis suffisants en l'état (le doc 04 admet « ou presque, avec justification ») ».

## Critères du doc 04 (§1), face au relevé de J1 ([journal](j1-tetragon.log))

| Critère | Mesure du 03/12/2026 | État |
|---|---|---|
| Release ≤ 6 mois | v1.8.0 du 30/10/2026 ; 4 releases en un an | tenu |
| Commits sur 90 jours | 702 | tenu |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | 36 comptes humains, le plus actif à 15 % ; 8 comptes de fusion | contributeurs tenus ; **employeurs non établis** |
| Processus de sécurité | SECURITY.md à la racine ; 3 avis publiés en un an (non lus) | tenu |
| Releases signées avec provenance, vérifiées sur les images OCI | pièces de release : sommes `.sha256sum`, sans signature ni provenance ; **images et chart non lus** | **non établi** |
| Délai de correction des CVE | non relevé | non établi |
| CLA et éditeur unique | non relevé (organisation `cilium`, comme Cilium) | non établi |
| OpenSSF Scorecard ≥ 6 | « n/d » par l'API | **non établi** |

Le doc 04 classe « Sain » quand « Tous les critères sont remplis (ou presque, avec justification) ». La justification est celle de l'option retenue. Aucune règle « Risqué » n'est atteinte.

## Portée

- Le verdict ne vaut ni téléchargement, ni installation, ni changement du cluster.
- Le chemin critique n'est pas tranché. Le doc 04 (ligne 4) ne demande explicitement un plan de sortie que pour un projet « À surveiller » du chemin critique.
- Restent à lire à l'installation : signatures des images et du chart, et les 3 avis de sécurité.
- *Additif du 03/12/2026 (J3, [résultats](j3-predictions.md))* : les 3 avis sont lus, aucun ne touche la v1.8.0. La signature des images par cosign est documentée (`installation/verify.md`, ligne 18), mais n'est pas vérifiée. Aucune provenance n'est citée. Le chart n'est pas lu au-delà du motif cherché. Ces critères restent non établis.
