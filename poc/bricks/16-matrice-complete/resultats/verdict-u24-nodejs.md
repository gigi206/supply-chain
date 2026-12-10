# Brique 16, Ubuntu 24.04 : grille du verdict de nodejs de noble au doc 04 (préparée à sec)

Écrite le 10/12/2026, à partir de 22:37:44Z (`date -u`), après le verdict de noble ([`verdict-u24.md`](verdict-u24.md) : « À surveiller, chemin critique », hors `universe`). **Lecture locale seulement** : toutes les mesures citées sont déjà archivées. Aucune requête, ni vers nodejs.org ni vers une page de politique d'Ubuntu.

## Objet

La source `nodejs` de noble : binaires `nodejs`, `libnode109`, `libnode-dev` et `nodejs-doc`, tous en `18.19.1+dfsg-6ubuntu5`, dans **`noble/universe` seulement** ([`u24-sante-lecture.log`](u24-sante-lecture.log), ligne 7 ; [`u24-releve-lecture.log`](u24-releve-lecture.log), ligne 24).

Usage : dépendance de construction du deb (`Build-Depends: debhelper-compat (= 13), nodejs`, [`debian/control`](../debian12/packaging/debian/control), ligne 5). Ces renvois sont ceux du paquetage de bookworm ; celui de noble n'est pas encore écrit (le dessin ne prévoit qu'un `debian/changelog` propre, [`u24-dessin.md`](u24-dessin.md), ligne 50). Pendant le build, nodejs exécute le script de l'interface web : `cd web && node build.mjs` ([`debian/rules`](../debian12/packaging/debian/rules), ligne 18). Il tourne donc dans le chroot de build, sur le chemin critique ; il n'est pas livré dans le deb.

## Ce que le verdict de nodejs 18 du 07/12 ne couvre pas

Le doc 04 (ligne 153) porte « À surveiller, chemin critique » pour nodejs 18, mais son objet est le paquet **Debian** `18.20.4+dfsg-1~deb12u2` de bookworm, avec `deb12u3` dans `-security`. Son bras « distribution » s'appuie sur cette correction, pondérée par le précédent de dnf 4 ([`verdict-d12.md`](verdict-d12.md), lignes 107 à 118). **Rien de cela ne se transpose** : la copie d'Ubuntu est une autre version, d'une autre archive, sans correction.

## Grille

| Critère ou cas (doc 04, §1) | Mesure | Lecture |
|---|---|---|
| Amont : release ≤ 6 mois, et cas « Risqué » à plus de 12 mois | dernière 18.x : v18.20.8 du 2025-03-27, lue le 07/12 dans `index.json` de nodejs.org, non signé ([`d12-sante-lecture.log`](d12-sante-lecture.log), ligne 88) ; **623 jours** au 10/12/2026. Le projet publie encore (20.x du 2026-03-24, même journal) | **remplit le cas « Risqué » lu par ligne de version**, comme pour bookworm. La fin de vie déclarée par l'amont n'est pas mesurée |
| Version d'Ubuntu face à sa ligne | 18.19.1, alors que la ligne 18.x est allée jusqu'à 18.20.8 | Ubuntu est **en retard sur sa propre ligne amont** ; quelles versions intermédiaires portaient des corrections de sécurité n'est pas mesuré |
| Distribution : corrections | **aucun paquet de la source `nodejs`** dans `noble-updates`, `noble-security` ni `noble-backports`, à T (`20261210T000000Z`) ; 959 jours depuis la sortie de noble (2024-04-25) | **aucune correction** dans l'archive publique |
| Distribution : régime de `universe` | `noble-security` corrige 796 sources de `universe` (cumul), mais pas `nodejs` ; politique écrite de `universe` **non lue** ; ce qu'Ubuntu corrigerait hors de l'archive publique **n'est pas vu** | **non établi** ; la seule mesure va contre la ligne 24 du doc 04 (« si le processus sécurité de la distro s'applique ») |
| Contributeurs, employeurs, Scorecard, délai des CVE, CLA | non mesurés pour le paquet d'Ubuntu | **non établi** |

## Règle « Risqué »

| Cas (doc 04, §1) | Au 10/12/2026 |
|---|---|
| Aucune release depuis plus de 12 mois | **oui, lu par ligne de version amont** : 18.x, 623 jours (même lecture que le 07/12 pour bookworm). C'est **le seul cas réalisé** |
| Projet archivé | non (le projet Node.js publie) |
| Mainteneur unique sans soutien | non mesuré pour la copie d'Ubuntu |
| Compromission non résolue | non recherchée |

L'absence de correction dans l'archive **n'est pas un cas « Risqué »** : c'est la **pondération** qui avait porté bookworm (précédent de dnf 4), et elle manque ici. Elle n'est donc pas un motif à part. Sinon, elle vaudrait aussi pour mmdebstrap 1.4.3 (même poche, aucune correction, requis par l'amorce et la racine « quel que soit le sort de nodejs », [`u24-dessin.md`](u24-dessin.md), ligne 13), et la sortie « Node amont » ne sauverait plus la cible.

**Les deux bras manquent.** Pour bookworm, la ligne amont morte était compensée par une correction de la distribution (précédent de dnf 4). Ici, rien ne compense : le cas « Risqué » de la ligne amont reste entier.

**Portée** : ce verdict ne vaut que pour la source `nodejs`. Le régime de `universe` reste non établi ; mmdebstrap 1.4.3, aussi dans `universe` et sans correction, se traite à la question des outils.

## Options

| Option | Effet |
|---|---|
| Risqué | Interdit. Le deb de noble ne se construit plus avec le nodejs de l'archive : la cible est à revoir. La sortie se choisit dans un second envoi : retirer la cible Ubuntu 24.04, ou évaluer un Node amont d'une ligne maintenue dans le chroot, comme Go amont (choix neuf, jamais évalué, avec son propre verdict au doc 04) |
| À surveiller | Demande une exception explicite du propriétaire, comme pour dnf 4 le 18/11 (« critère Risqué levé par décision du propriétaire », doc 04, ligne 221) ; sans le précédent de dnf 4, aucune pondération mesurée ne la soutient. Justification à écrire, non mesurée à ce jour |
| Sans entrée | Comme le nodejs de trixie (ligne 24 : processus de sécurité de la distribution). Mais ce processus n'est pas établi pour `universe`, et la mesure faite le contredit pour cette source. La ligne 18.x sans release depuis 623 jours ne serait alors écrite nulle part |

**Recommandation : Risqué.** C'est la lecture à la lettre : le cas « aucune release depuis plus de 12 mois » est réalisé pour la ligne 18.x, et la pondération qui l'avait levé pour bookworm manque. « À surveiller » demanderait une exception sans appui mesuré ; « Sans entrée » s'appuierait sur un processus de sécurité que la seule mesure contredit pour cette source.

Cette liste diffère de celle annoncée après SA (sans entrée, Risqué, retrait de la cible, Node amont) : le retrait et Node amont passent au second envoi, puisqu'ils ne sont des sorties que si la réponse est « Risqué » ; « À surveiller » s'ajoute, comme exception possible.

**Statut** : répondue, « Risqué (Reco.) », verbatim, réponse reçue à 2026-12-10T22:40:47Z (question posée à 22:40:43Z) ; inscrit au doc 04 en additif à la ligne 155 à 2026-12-10T22:41:10Z. La cible Ubuntu 24.04 est **suspendue** jusqu'au second envoi.

**Second envoi** (seulement si « Risqué ») : la sortie, retirer la cible Ubuntu 24.04 ou évaluer Node amont. Elle n'est pas posée dans le même envoi, puisque sa recommandation dépend de ce verdict. D'ici là, docs/03 (ligne 41) et le README de la 16 disent la cible **suspendue**. Le second envoi rappellera que `universe` reste requis par mmdebstrap, donnera le cumul lu dans le chrono face aux 8 pw (règle des 2×), et sa recommandation sera relue par le conseiller.

**Inscription prévue**, en **additif**, sans ligne insérée (règle consignée le 07/12), avec la date et l'heure de la réponse :

| Réponse | Emplacement au doc 04 |
|---|---|
| Risqué | additif à la ligne 155, dernière ligne « Risqué → interdit » (pulp-oci-images) ; la ligne 227 (plan de sortie) n'est pas touchée avant le choix de la sortie |
| À surveiller | additif à la ligne 153 (« À surveiller, chemin critique », bookworm et nodejs 18), avec la justification écrite ; additif à la ligne 227 pour le plan de sortie |
| Sans entrée | aucune inscription au doc 04 ; la décision est consignée dans cette grille, docs/03 (ligne 41) et le README de la 16 |

## Relectures

- Relecture du conseiller faite **après** le commit `48006310`, avant la question. Retouches faites ensuite : table « Règle Risqué » (un seul cas réalisé, ligne amont) ; absence de correction ramenée à une pondération manquante ; portée limitée à la source `nodejs` (mmdebstrap à la question des outils) ; exemple de justification non mesuré retiré ; emplacement de l'inscription par réponse ; liste d'options expliquée ; recommandation écrite.
- **Ces retouches ne sont pas relues** par le conseiller.
