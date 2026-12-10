# Brique 16, Ubuntu 24.04 : grille du verdict de mmdebstrap 1.4.3 de noble au doc 04 (préparée à sec)

Écrite le 10/12/2026, à partir de 22:47:24Z (`date -u`), après le verdict « Risqué » de nodejs de noble ([`verdict-u24-nodejs.md`](verdict-u24-nodejs.md)). **Lecture locale seulement**, sans requête. Une lecture locale a été ajoutée après la relecture : le changelog Debian d'un `.deb` de mmdebstrap déjà en cache (`mmdebstrap_1.5.7-1+deb13u1_all.deb`, dans le cache de la brique 09, empreinte `df731ee9…`), extrait sans réseau. Posée **avant** la question de sortie ([`u24-sortie-question.md`](u24-sortie-question.md)), dont la recommandation dépend de ce verdict. sbuild n'est pas traité ici : il ne conditionne pas la sortie.

## Objet

mmdebstrap `1.4.3-6`, dans **`noble/universe` seulement**, sans version dans `-updates`, `-security` ni `-backports` à T (`20261210T000000Z`) ([`u24-sante-lecture.log`](u24-sante-lecture.log), ligne 15 ; [`u24-releve-lecture.log`](u24-releve-lecture.log), lignes 28 et 35). Dans le dessin, il installe la racine et le chroot de noble depuis l'amorce `ubuntu:24.04` ; `universe` est donc requis « quel que soit le sort de nodejs » ([`u24-dessin.md`](u24-dessin.md), ligne 13). C'est un outil de construction, sur le chemin critique de la cible.

## Précédents lus

- **Amont** : mmdebstrap est « À surveiller » au doc 04, ligne 167 (tag 1.6.0 du 03/10/2026, 70 commits sur 90 jours, mainteneur quasi unique), avec la mention « Paquet Debian épinglé ». Ce verdict porte sur l'amont et sur le paquet de Debian, pas sur la copie d'Ubuntu.
- **bookworm** : aucun précédent. La racine bookworm a été écartée ([`d12-dessin.md`](d12-dessin.md), ligne 75) ; le chroot de bookworm est installé par mmdebstrap 1.5.7 de la racine trixie. mmdebstrap de bookworm n'a jamais servi, et n'a pas de verdict.
- **osbuild** : admis **sans entrée** le 05/12, dans l'option « À surveiller » choisie pour l'image CentOS Stream (question 9, réponse à 2026-12-05T14:04:00Z ; [`verdict-j3.md`](verdict-j3.md), lignes 317, 330 et 341). Mais osbuild est l'outil qui **a produit une image**, pas un outil que notre build exécute. Ce précédent ne couvre donc pas mmdebstrap, qui installe la racine et le chroot : **« Sans entrée » n'a pas de précédent direct**. ([`d12-sante-predictions.md`](d12-sante-predictions.md), ligne 21, le rapporte de seconde main ; [`j4-predictions.md`](j4-predictions.md), ligne 9, parlait d'un « trou assumé » avant la décision.)

## Grille

| Critère ou cas | Mesure | Lecture |
|---|---|---|
| Aucune release depuis plus de 12 mois (projet) | l'amont publie : tag 1.6.0 du 03/10/2026 (doc 04, ligne 167) | **non réalisé** |
| Le même cas, lu par ligne de version (lecture de nodejs) | pour nodejs, 18.x est une ligne parce que l'amont en publie **une autre en parallèle** (20.x du 2026-03-24, mesuré). Pour mmdebstrap, les lignes parallèles de l'amont ne sont **pas mesurées**. Le changelog Debian lu montre une seule suite : 1.4.3-1 le 01/02/2024 (« New upstream version 1.4.3 »), 1.4.3-6 le 27/02/2024, puis 1.5.0-1 le 14/05/2024, jusqu'à 1.5.7-1+deb13u1 le 16/08/2025 (mise à jour stable de Debian, sans correction de sécurité) | **cas non établi**. Sans ligne parallèle mesurée, la lecture par ligne vaudrait pour tout paquet d'une poche figée |
| Âge de la copie d'Ubuntu | 1.4.3-6 n'existe que dans `noble`, figée au 2024-04-25 : **au moins 959 jours** ; 1.4.3 date du 01/02/2024 (changelog Debian), remplacée par 1.5.0 le 14/05/2024 | l'âge seul ne réalise aucun cas « Risqué » (ligne précédente) |
| Corrections de la distribution | **aucune** dans l'archive publique depuis la sortie | pondération **absente**, comme pour nodejs ; ce n'est pas un cas « Risqué » ([`verdict-u24-nodejs.md`](verdict-u24-nodejs.md), section « Règle Risqué ») |
| Corrections de sécurité de l'outil | le changelog Debian lu, de 1.4.3 à 1.5.7-1+deb13u1 (16/08/2025), ne cite **aucune CVE ni correction de sécurité** (deux mentions de « security » : des miroirs `security`, pas des failles). Après le 16/08/2025 (1.6.0 du 03/10/2026 compris) : non lu | **différence avec nodejs** : rien, jusqu'en août 2025, n'était à reporter dans `noble`. Ce n'est pas une preuve d'absence de faille |
| Régime de `universe` | non établi ; la politique écrite n'est pas lue | la ligne 24 du doc 04 ne s'appuie sur rien de mesuré pour cette source |
| Contributeurs, Scorecard, délai des CVE, CLA | pour l'amont : doc 04, ligne 167 ; pour la copie d'Ubuntu : non mesurés | **non établi** |

## Options

| Option | Effet | Inscription au doc 04 |
|---|---|---|
| À surveiller | Additif au verdict d'amont : la copie d'Ubuntu 1.4.3-6, sans correction depuis la sortie, est admise sous surveillance. Retour à « Risqué » au ré-audit si l'amont cesse de publier (cas du projet), ou si une correction de sécurité de mmdebstrap paraît (changelog Debian ou annonce de l'amont) sans paquet plus récent que 1.4.3-6 dans `noble-security` ; point de comparaison : [`u24-sante-lecture.log`](u24-sante-lecture.log), ligne 15. Plan de sortie : retirer la cible ; une autre voie (une racine qui n'emploie pas cette copie, ce qui recoupe la graine refusée le 10/12) **n'est pas évaluée** | additif à la ligne 167 (verdict) et à la ligne 211 (plan de sortie : « sbuild / mmdebstrap ») |
| Sans entrée | Par le §1 (ligne 24 : outil de distribution sous le processus de sécurité de la distribution). Pas de précédent direct (osbuild a produit une image, il ne tourne pas dans le build) ; le processus de sécurité de `universe` n'est pas établi, et rien n'est corrigé pour cette source | aucune ; décision consignée dans cette grille, docs/03 (ligne 41) et le README de la 16 |
| Risqué | Interdit. Aucun cas n'est réalisé à la lettre : ce serait une décision du propriétaire sur la seule absence de correction. Elle vaudrait aussi, par cohérence, pour les autres paquets de `universe` sans correction. La sortie « Node amont » ne sauverait plus la cible | additif à la ligne 155 |

**Recommandation : À surveiller.** C'est la lecture à la lettre : aucun cas « Risqué » n'est établi, et l'amont est déjà « À surveiller ». « Sans entrée » n'a pas de précédent direct et bute sur le processus de sécurité de `universe`, non établi. « Risqué » serait une décision sur la seule absence de correction, que la grille de nodejs n'a pas retenue comme motif ; ici, de plus, le changelog lu ne montre aucune correction de sécurité à reporter jusqu'en août 2025.

**Portée** : la source `mmdebstrap` seulement. sbuild se traitera plus tard, si la cible continue.

**Statut** : répondue, « À surveiller (Reco.) », verbatim, réponse reçue à 2026-12-10T22:51:06Z (question posée à 22:51:01Z) ; inscrit au doc 04 en additif aux lignes 167 et 211 à 2026-12-10T22:51:33Z. Node amont reste une sortie possible.

**Effet sur la sortie** : « À surveiller » ou « Sans entrée » laissent Node amont comme sortie possible ; « Risqué » la ferme, et la sortie se réduit à retirer la cible ou à la laisser suspendue (une racine sans cette copie, qui recoupe la graine refusée, n'est pas évaluée).

## Relectures

- Relecture du conseiller faite **après** le commit `3c4ebbe2`. Retouches faites ensuite : lignes parallèles « non mesurées » et cas « non établi » ; changelog Debian lu en local (dates de 1.4.3 et 1.5.0, aucune correction de sécurité jusqu'au 16/08/2025) ; précédent d'osbuild décrit tel que décidé, sans portée sur mmdebstrap ; voie d'une autre racine dite non évaluée aux deux endroits ; plan de sortie (ligne 211) et point de comparaison du retour à « Risqué » ; recommandation et portée écrites.
- **Ces retouches ne sont pas relues** par le conseiller.
