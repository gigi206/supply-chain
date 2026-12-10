# Brique 16, Ubuntu 24.04 : grille du verdict de mmdebstrap 1.4.3 de noble au doc 04 (préparée à sec)

Écrite le 10/12/2026, à partir de 22:47:24Z (`date -u`), après le verdict « Risqué » de nodejs de noble ([`verdict-u24-nodejs.md`](verdict-u24-nodejs.md)). **Lecture locale seulement**, sans requête. Posée **avant** la question de sortie ([`u24-sortie-question.md`](u24-sortie-question.md)), dont la recommandation dépend de ce verdict. sbuild n'est pas traité ici : il ne conditionne pas la sortie.

## Objet

mmdebstrap `1.4.3-6`, dans **`noble/universe` seulement**, sans version dans `-updates`, `-security` ni `-backports` à T (`20261210T000000Z`) ([`u24-sante-lecture.log`](u24-sante-lecture.log), ligne 15 ; [`u24-releve-lecture.log`](u24-releve-lecture.log), lignes 28 et 35). Dans le dessin, il installe la racine et le chroot de noble depuis l'amorce `ubuntu:24.04` ; `universe` est donc requis « quel que soit le sort de nodejs » ([`u24-dessin.md`](u24-dessin.md), ligne 13). C'est un outil de construction, sur le chemin critique de la cible.

## Précédents lus

- **Amont** : mmdebstrap est « À surveiller » au doc 04, ligne 167 (tag 1.6.0 du 03/10/2026, 70 commits sur 90 jours, mainteneur quasi unique), avec la mention « Paquet Debian épinglé ». Ce verdict porte sur l'amont et sur le paquet de Debian, pas sur la copie d'Ubuntu.
- **bookworm** : aucun précédent. La racine bookworm a été écartée ([`d12-dessin.md`](d12-dessin.md), ligne 75) ; le chroot de bookworm est installé par mmdebstrap 1.5.7 de la racine trixie. mmdebstrap de bookworm n'a jamais servi, et n'a pas de verdict.
- **osbuild** : outil de distribution admis **sans entrée** le 05/12, par le §1 du doc 04 (ligne 24 : l'absence d'un critère « n'est pas bloquante si le processus sécurité de la distro s'applique ») ([`d12-sante-predictions.md`](d12-sante-predictions.md), ligne 21).

## Grille

| Critère ou cas | Mesure | Lecture |
|---|---|---|
| Aucune release depuis plus de 12 mois (projet) | l'amont publie : tag 1.6.0 du 03/10/2026 (doc 04, ligne 167) | **non réalisé** |
| Le même cas, lu par ligne de version (lecture de nodejs) | pour nodejs, 18.x est une ligne parce que l'amont en publie **une autre en parallèle** (20.x du 2026-03-24, mesuré). Pour mmdebstrap, **aucune ligne parallèle n'est mesurée** : l'amont publie une seule suite de versions | **critère non applicable** tel que mesuré. Sans ce critère, la lecture par ligne vaudrait pour tout paquet d'une poche figée |
| Âge de la copie d'Ubuntu | 1.4.3-6 n'existe que dans `noble`, figée au 2024-04-25 : **au moins 959 jours** ; date d'amont de 1.4.3 non lue | l'âge seul ne réalise aucun cas « Risqué » (ligne précédente) |
| Corrections de la distribution | **aucune** dans l'archive publique depuis la sortie | pondération **absente**, comme pour nodejs ; ce n'est pas un cas « Risqué » ([`verdict-u24-nodejs.md`](verdict-u24-nodejs.md), section « Règle Risqué ») |
| Régime de `universe` | non établi ; la politique écrite n'est pas lue | la ligne 24 du doc 04 ne s'appuie sur rien de mesuré pour cette source |
| Contributeurs, Scorecard, délai des CVE, CLA | pour l'amont : doc 04, ligne 167 ; pour la copie d'Ubuntu : non mesurés | **non établi** |

## Options

| Option | Effet | Inscription au doc 04 |
|---|---|---|
| À surveiller | Additif au verdict d'amont : la copie d'Ubuntu 1.4.3-6, sans correction depuis la sortie, est admise sous surveillance. Retour à « Risqué » au ré-audit si l'amont cesse de publier (cas du projet), ou si une compromission de mmdebstrap est publiée sans correction dans `noble`. Plan de sortie : retirer la cible ; ou une racine qui n'emploie pas cette copie (non évalué) | additif à la ligne 167 |
| Sans entrée | Comme osbuild : outil de distribution, sous le §1 (ligne 24). Mais le processus de sécurité de `universe` n'est pas établi, et rien n'est corrigé pour cette source | aucune ; décision consignée dans cette grille, docs/03 (ligne 41) et le README de la 16 |
| Risqué | Interdit. Aucun cas n'est réalisé à la lettre : ce serait une décision du propriétaire sur la seule absence de correction. Elle vaudrait aussi, par cohérence, pour les autres paquets de `universe` sans correction. La sortie « Node amont » ne sauverait plus la cible | additif à la ligne 155 |

**Recommandation** : écrite au moment de poser la question, après la relecture du conseiller.

**Effet sur la sortie** : « À surveiller » ou « Sans entrée » laissent Node amont comme sortie possible ; « Risqué » la ferme, et la sortie se réduit à retirer la cible ou à la laisser suspendue.

## Relectures

- La relecture du conseiller se fait après le commit de cette grille, avant la question.
