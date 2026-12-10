# Brique 16, Ubuntu 24.04 : grille du verdict de noble au doc 04 (préparée à sec)

Écrite le 10/12/2026, à partir de 22:29:34Z (`date -u`), après SA ([`u24-sante-predictions.md`](u24-sante-predictions.md)). Retouchée à partir de 22:34:01Z (`date -u`) après la relecture du conseiller (section « Relectures »). **Lecture locale seulement.** Le conseiller a demandé cette grille avant toute question, sans analogie avec bookworm.

Un verdict par envoi : **noble d'abord** ; nodejs de noble ensuite (son texte dépend de celui-ci) ; les outils (mmdebstrap, sbuild) si un additif s'impose.

## Pourquoi pas d'analogie avec bookworm

Le verdict de bookworm (« À surveiller, chemin critique », 07/12) s'appuie sur un **support régulier terminé** (`eol` dépassé le 2026-07-11), pondéré par le précédent de dnf 4 ([`verdict-d12.md`](verdict-d12.md), lignes 8 à 60). **noble est en support régulier** : `eol` au 2029-05-31 (SA4). Cet appui ne se transpose pas. Le point 2 du README de la 16 demande un verdict pour les distributions que la brique introduit : « Un projet sans entrée ne sert pas avant un verdict du propriétaire ».

## Grille du doc 04 (§1), à la lettre

Critères lus dans le doc 04, lignes 9 à 16 (les huit). Une distribution n'est pas un dépôt de code : plusieurs critères ne s'y appliquent pas tels quels.

| Critère | Mesure (SA, relevé) | Lecture |
|---|---|---|
| Release ≤ 6 mois | `noble` est une poche figée au 2024-04-25 (`Date` de son `InRelease`). `noble-security` est publiée et signée le 09/12/2026 à 22:03:56Z ([`u24-releve-reseau.log`](u24-releve-reseau.log), ligne 30) ; cette date prouve une publication vivante, pas une correction récente. Preuve datée : `distro-info-data 2026.10.12-0ubuntu0.24.04.1`, pris dans `noble-security/main` ([`u24-sante-reprise.log`](u24-sante-reprise.log), ligne 11), porte en tête de son changelog une entrée du **12/10/2026** (lue dans le `.deb` extrait, cache `16/u24-sante`) ; c'est une **mise à jour de données**, pas une correction de sécurité | **tenu**, daté au 12/10/2026 par un paquet de `-security`, selon la définition de la release inscrite pour bookworm (doc 04, ligne 153) : une publication signée de `-security` portant des paquets plus récents qu'au relevé précédent |
| Commits sur 90 jours | sans objet. `noble-security` porte des corrections pour 492 sources de `main` et 796 de `universe` ([`u24-sante-lecture.log`](u24-sante-lecture.log), lignes 3 et 4), mais c'est un **cumul depuis la sortie** (959 jours), sans date par paquet | **non établi** sur 90 jours |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | non mesuré | **non établi** |
| Processus de sécurité | `eol` 2029-05-31, `eol-server` 2029-05-31, `eol-esm` 2034-04-25 (`distro-info-data` de l'archive à T, SA4) ; `universe` reçoit des corrections, mais **ni nodejs ni mmdebstrap** n'en ont aucune depuis la sortie ; la politique écrite de `universe` n'est pas lue | **support régulier en cours** ; régime de `universe` **non établi** |
| Releases signées avec provenance | `InRelease` signés par `…871920D1991BC93C`, **ancrée par le trousseau de l'hôte seul** (J2, partie A ; aucun second canal) ; pas de provenance au sens SLSA | signatures tenues, **ancre faible** ; provenance sans objet |
| Délai de correction des CVE | non mesuré | **non établi** |
| CLA combiné à un éditeur unique | éditeur unique (Canonical) ; CLA non lu ; licences par paquet, pas de licence unique de la distribution | **non établi** ; risque de changement de licence sans objet au niveau de la distribution (chaque paquet garde la sienne) |
| Scorecard ≥ 6 | hors GitHub | **non établi** (n/a) |
| Maturité (§1, à part) | LTS, 24.04 | sans objet |

## Règle « Risqué »

| Cas (doc 04, §1) | Au 10/12/2026 | Plus tard |
|---|---|---|
| Aucune release depuis plus de 12 mois | non (paquet de `-security` daté du 12/10/2026, publication signée du 09/12/2026) | si `-security` cesse de publier |
| Projet archivé | non | `eol` atteint le 2029-05-31 (support régulier) ; ESM au-delà, **hors de l'archive publique, non vu** |
| Mainteneur unique sans soutien | non (distribution) | — |
| Compromission non résolue | non recherchée | — |

## Plan de sortie et retour à « Risqué » (proposés)

- **Plan de sortie** (doc 04, §6) : retirer la cible Ubuntu 24.04 de la matrice. Rien d'autre que cette cible ne dépend de noble : hors des fichiers `u24-*` et des jalons J1 à J3 de la 16 (amorces), `noble` n'apparaît que dans la brique 15, comme nom de dossier lu sur le dépôt de Ceph (`j3-depot.log`), sans usage.
- **Retour à « Risqué »**, testable au ré-audit trimestriel :
  - `eol` atteint (2029-05-31, date de l'archive à T) ;
  - ou `-security` ne porte rien de plus récent qu'au relevé précédent. **Point de comparaison** : [`u24-sante-lecture.log`](u24-sante-lecture.log), lignes 3 et 4 (6 552 binaires de `main` et 6 061 de `universe` dans `noble-security` à T), et la `Date` de [`u24-releve-reseau.log`](u24-releve-reseau.log), ligne 30. Le cache `16/u24` disparaît au verrou : ces deux fichiers suivis restent ;
  - ou une révision de `distro-info-data` avance `eol`.

## Question : verdict de noble au doc 04

| Option | Effet |
|---|---|
| **À surveiller** | « À surveiller, chemin critique ». Critères non établis (commits sur 90 jours, contributeurs, délai des CVE, CLA, Scorecard), ancre de la clé par l'hôte seul, régime de `universe` non établi. Inscription : la définition de la release, le plan de sortie et le retour à « Risqué » ci-dessus |
| Sain | Les critères non établis et l'ancre faible sont admis, justification à écrire (doc 04 : « ou presque, avec justification ») |
| Sans entrée | Comme trixie et Rocky aujourd'hui : le doc 04 n'a pas d'entrée pour ces distributions, seulement pour leurs images (lignes 195 et 196) ; la ligne 24 ne parle que des outils de distribution. Mais le point 2 du README de la 16 demande un verdict pour ce que la brique introduit, et bookworm en a reçu un (ligne 153) |
| Risqué | Interdit : la cible est à revoir (plan de sortie). Aucun cas n'est réalisé |

**Recommandation : À surveiller.** C'est la lecture à la lettre de la règle : « un critère manque » suffit, et cinq critères ne sont pas établis. « Sain » demanderait de justifier ces manques, et l'ancre de la clé par l'hôte seul resterait. « Sans entrée » laisserait la cible sans verdict, contre le point 2 du README de la 16. Aucun cas de « Risqué » n'est réalisé.

**Portée** : le verdict de noble ne couvre **pas** les paquets pris dans `universe`. Leur régime reste non établi ; il se tranche à la question suivante, celle de nodejs de noble. *Note du 10/12/2026 (écrite après 22:40:28Z, `date -u`) : inexact. La question de nodejs ne tranche que la source `nodejs` ; le régime de `universe` reste non établi, et mmdebstrap se traite à la question des outils ([`verdict-u24-nodejs.md`](verdict-u24-nodejs.md)).*

**Statut** : répondue, « À surveiller (Reco.) », verbatim, réponse reçue à 2026-12-10T22:35:05Z (question posée à 22:34:36Z) ; inscrit au doc 04 en additif aux lignes 153 et 227 à 2026-12-10T22:36:04Z.

**Inscription prévue** : en **additif** au doc 04, sans ligne insérée (règle consignée le 07/12 ; « règle du 18/11 » était inexact), avec la date et l'heure de la réponse.

## Relectures

- Relecture du conseiller faite **après** le commit `a173e247`, avant la question. Retouches faites ensuite : critère du CLA ajouté ; « commits sur 90 jours » passé de « tenu par analogie » à « non établi » ; release datée par le changelog de `distro-info-data` (mise à jour de données, pas une correction de sécurité) ; définition de la release dite inscrite (ligne 153) ; absence d'entrée pour trixie et Rocky vérifiée (grep du doc 04) ; dépendances à noble cherchées hors `u24-*` ; point de comparaison du retour à « Risqué » nommé ; recommandation et portée écrites.
- **Ces retouches ne sont pas relues** par le conseiller.
