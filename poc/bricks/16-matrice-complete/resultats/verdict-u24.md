# Brique 16, Ubuntu 24.04 : grille du verdict de noble au doc 04 (préparée à sec)

Écrite le 10/12/2026, à partir de 22:29:34Z (`date -u`), après SA ([`u24-sante-predictions.md`](u24-sante-predictions.md)). **Lecture locale seulement.** Le conseiller a demandé cette grille avant toute question, sans analogie avec bookworm.

Un verdict par envoi : **noble d'abord** ; nodejs de noble ensuite (son texte dépend de celui-ci) ; les outils (mmdebstrap, sbuild) si un additif s'impose.

## Pourquoi pas d'analogie avec bookworm

Le verdict de bookworm (« À surveiller, chemin critique », 07/12) s'appuie sur un **support régulier terminé** (`eol` dépassé le 2026-07-11), pondéré par le précédent de dnf 4 ([`verdict-d12.md`](verdict-d12.md), lignes 8 à 60). **noble est en support régulier** : `eol` au 2029-05-31 (SA4). Cet appui ne se transpose pas. Le point 2 du README de la 16 demande un verdict pour les distributions que la brique introduit : « Un projet sans entrée ne sert pas avant un verdict du propriétaire ».

## Grille du doc 04 (§1), à la lettre

Critères lus dans le doc 04, lignes 9 à 16. Une distribution n'est pas un dépôt de code : plusieurs critères ne s'y appliquent pas tels quels.

| Critère | Mesure (SA, relevé) | Lecture |
|---|---|---|
| Release ≤ 6 mois | `noble` est une poche figée au 2024-04-25 (`Date` de son `InRelease`) ; les publications signées de `-security` et de `-updates` sont datées du 09/12/2026 (22:03:56Z et 20:49:23Z) | **tenu**, si une publication signée de `-security` qui porte des corrections compte comme release (même définition que celle proposée pour bookworm) |
| Commits sur 90 jours | sans objet ; à la place, `noble-security` porte des corrections pour 492 sources de `main` et 796 de `universe`, sans date par paquet | **tenu par analogie** |
| ≥ 3 contributeurs actifs, d'au moins 2 employeurs | non mesuré | **non établi** |
| Processus de sécurité | `eol` 2029-05-31, `eol-server` 2029-05-31, `eol-esm` 2034-04-25 (`distro-info-data` de l'archive à T, SA4) ; `universe` reçoit des corrections, mais **ni nodejs ni mmdebstrap** n'en ont aucune depuis la sortie ; la politique écrite de `universe` n'est pas lue | **support régulier en cours** ; régime de `universe` **non établi** |
| Releases signées avec provenance | `InRelease` signés par `…871920D1991BC93C`, **ancrée par le trousseau de l'hôte seul** (J2, partie A ; aucun second canal) ; pas de provenance au sens SLSA | signatures tenues, **ancre faible** ; provenance sans objet |
| Scorecard ≥ 6 | hors GitHub | **non établi** (n/a) |
| Délai de correction des CVE | non mesuré | — |
| Maturité | LTS, 24.04 | sans objet |

## Règle « Risqué »

| Cas (doc 04, §1) | Au 10/12/2026 | Plus tard |
|---|---|---|
| Aucune release depuis plus de 12 mois | non (publications signées du 09/12/2026) | si `-security` cesse de publier |
| Projet archivé | non | `eol` atteint le 2029-05-31 (support régulier) ; ESM au-delà, **hors de l'archive publique, non vu** |
| Mainteneur unique sans soutien | non (distribution) | — |
| Compromission non résolue | non recherchée | — |

## Plan de sortie et retour à « Risqué » (proposés)

- **Plan de sortie** (doc 04, §6) : retirer la cible Ubuntu 24.04 de la matrice. Rien d'autre que cette cible ne dépend de noble.
- **Retour à « Risqué »**, testable au ré-audit trimestriel :
  - `eol` atteint (2029-05-31, date de l'archive à T) ;
  - ou `-security` ne porte rien de plus récent qu'au relevé précédent ;
  - ou une révision de `distro-info-data` avance `eol`.

## Question : verdict de noble au doc 04

| Option | Effet |
|---|---|
| **À surveiller** | « À surveiller, chemin critique ». Critères non établis (contributeurs, Scorecard, délai des CVE), ancre de la clé par l'hôte seul, régime de `universe` non établi. Inscription : la définition de la release, le plan de sortie et le retour à « Risqué » ci-dessus |
| Sain | Les critères non établis et l'ancre faible sont admis, justification à écrire (doc 04 : « ou presque, avec justification ») |
| Sans entrée | Comme trixie aujourd'hui (§1, ligne 24 : processus de sécurité de la distribution). Mais le point 2 du README de la 16 demande un verdict pour ce que la brique introduit |
| Risqué | Interdit : la cible est à revoir (plan de sortie). Aucun cas n'est réalisé |

**Recommandation** : écrite au moment de poser la question, après la relecture du conseiller.

**Inscription prévue** : en **additif** au doc 04, sans ligne insérée (règle du 18/11), avec la date et l'heure de la réponse.

## Relectures

- La relecture se fait après le commit, avant la question.
