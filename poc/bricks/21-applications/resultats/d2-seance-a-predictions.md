# Étape D, séance A dans la VM de rejeu : déroulé et prédictions

Écrit le 2026-12-29T23:31:37Z, avant tout allumage. Rien n'y est signé, rien n'est écrit dans Zot, le cluster reste éteint.

| Ordre | Étape | Effet | Attendu |
|---|---|---|---|
| 1 | `caddy-rv-domaine.sh demarrer-a` | Allume `sc-replay` et `sc-stockage` seules | ssh, Zot et Forgejo répondent |
| 2 | `caddy-rv-domaine.sh releve` | Lecture seule, sans sudo | DA-1 : Go 1.26.11, BuildKit 0.25.2, busybox statique et clé présents ; place **insuffisante** avant nettoyage |
| 3 | `caddy-rv-domaine.sh nettoyer` | **Supprime** dans la VM `/home/replay/u24rv`, `/var/tmp/u24rv-r4`, `/home/replay/d12rv`, `/var/tmp/d12rv-r4` | DA-2 : au moins 8 600 Mo libres |
| 4 | `rejeu-caddy.sh transporter` | Lit Zot et Forgejo en anonyme, copie dans la VM | DA-3 : deux bundles horodatés, quatre entrées distinctes |
| 5 | `rejeu-caddy.sh verifier` | Vérifie les vraies signatures et l'horodatage dans la VM | DA-4 : aucun KO, version `v2.11.9`, fin du build 2026-12-29T22:45:02Z |
| 6 | `rejeu-caddy.sh repetition` | Reconstruit, lien établi, en root dans la VM ; ne compte pas | DA-5 : image `df740531`, verdict PASSED, second moteur `dbc6eaec` ; aucun arrêt faute de mémoire |
| 7 | `rejeu-caddy.sh vsa_essai` | Essaie la décision, sans rien signer | DA-6 : refus, pour trois motifs avant l'échéance (lien au départ, lien à la fin, délai de 24 h), deux après |
| 8 | `caddy-rv-domaine.sh arreter-a` | Éteint les deux VM | DA-7 : éteintes, sans arrêt forcé |

**Ce que les suppressions font perdre** : les dossiers de travail des rejeux Ubuntu 24.04 et Debian 12. Leurs journaux et leurs VSA sont dans git. Un nouveau rejeu de ces paquets devrait refaire son environnement, téléchargements compris.

**Confiance** : haute pour DA-1, DA-3, DA-6 et DA-7 ; moyenne pour DA-2 (la place des restes n'est pas mesurée), pour DA-4 (premier essai du bundle git de Forgejo et des vraies signatures de caddy) et pour DA-5 (mémoire : 5 031 Mo au pic sur l'hôte, cache de fichiers compris, pour 5 931 Mo dans la VM).

**Ajouté après relecture par le conseiller (2026-12-29T23:35:05Z, avant tout allumage)**
- Un autre Go que 1.26.11 dans la VM arrête la séance : l'installer serait une autre question. La version de busybox est relevée, sans arrêter.
- Vérifié à la lecture : les fichiers et les clés que le script de l'hôte lit dans la VM sont bien écrits par les outils, et la ligne de lancement est celle de la brique 10. Les deux n'ont jamais tourné ensemble.

**Résultat (2026-12-30T09:17:49Z)** : DA-1 à DA-7 tenues, sans reprise ; détail dans le [README](../README.md).

**Reprises prévues** : corriger un script non signé et rejouer l'étape, sur le même périmètre. Une VM reste allumée le temps de la correction. Tout autre changement est une nouvelle question.
