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

**Les deux bras manquent.** Pour bookworm, la ligne amont morte était compensée par une correction de la distribution (précédent de dnf 4). Ici, rien ne compense : la ligne amont est sans release depuis plus de 12 mois, et la distribution n'a rien publié pour cette source depuis la sortie.

## Options

| Option | Effet |
|---|---|
| Risqué | Interdit. Le deb de noble ne se construit plus avec le nodejs de l'archive : la cible est à revoir. La sortie se choisit dans un second envoi : retirer la cible Ubuntu 24.04, ou évaluer un Node amont d'une ligne maintenue dans le chroot, comme Go amont (choix neuf, jamais évalué, avec son propre verdict au doc 04) |
| À surveiller | Demande une exception explicite du propriétaire, comme pour dnf 4 le 18/11 (« critère Risqué levé par décision du propriétaire », doc 04, ligne 221) ; sans le précédent de dnf 4, aucune pondération mesurée ne la soutient. Justification à écrire (par exemple : nodejs n'exécute que notre script de build, réseau coupé, non livré ; **non mesuré**) |
| Sans entrée | Comme le nodejs de trixie (ligne 24 : processus de sécurité de la distribution). Mais ce processus n'est pas établi pour `universe`, et la mesure faite le contredit pour cette source. La ligne 18.x sans release depuis 623 jours ne serait alors écrite nulle part |

**Recommandation** : écrite au moment de poser la question, après la relecture du conseiller.

**Second envoi** (seulement si « Risqué ») : la sortie. Elle n'est pas posée dans le même envoi, puisque sa recommandation dépend de ce verdict.

**Inscription prévue** : en **additif** au doc 04 (lignes 153 et 227), sans ligne insérée (règle consignée le 07/12), avec la date et l'heure de la réponse.

## Relectures

- La relecture du conseiller se fait après le commit de cette grille, avant la question.
