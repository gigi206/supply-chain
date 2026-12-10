# Brique 16, Ubuntu 24.04 : sortie après « Risqué » pour nodejs de noble (second envoi, préparé à sec)

Écrite le 10/12/2026, à partir de 22:43:15Z (`date -u`), après le verdict de nodejs de noble ([`verdict-u24-nodejs.md`](verdict-u24-nodejs.md) : « Risqué → interdit », réponse à 22:40:47Z). **Lecture locale seulement.** La cible Ubuntu 24.04 est **suspendue**.

## Ce qui bloque

- Le deb de la 16 exige `nodejs` à la construction (`Build-Depends`, [`debian/control`](../debian12/packaging/debian/control), ligne 5) : `node build.mjs` construit l'interface web ([`debian/rules`](../debian12/packaging/debian/rules), ligne 18).
- La seule source `nodejs` de noble est désormais « Risqué → interdit » (doc 04, additif de la ligne 155).
- **`universe` reste requis**, quel que soit le choix : mmdebstrap 1.4.3-6 n'existe que dans `noble/universe` et sert à l'amorce et à la racine ([`u24-dessin.md`](u24-dessin.md), ligne 13). Il n'a reçu aucune correction depuis la sortie, comme nodejs. Son verdict (question des outils) **n'est pas posé**. L'amont de mmdebstrap est « À surveiller » (doc 04, ligne 167 : tag 1.6.0 du 03/10/2026) ; 1.4.3-6 n'existe que dans `noble`, figée au 2024-04-25 : il y est depuis **au moins 959 jours** (date d'amont de 1.4.3 non lue).

## Options

| Option | Contenu | Prix lu ou non lu |
|---|---|---|
| **Node amont** (à évaluer, à sec d'abord) | Un Node.js amont d'une ligne maintenue, installé dans le chroot de noble, sur le modèle de Go amont (brique 07d, doc 04 ligne 226 : « À surveiller »). C'est aussi la sortie déjà écrite pour nodejs 18 de bookworm (doc 04, additif de la ligne 227). La réponse ne vaudrait qu'un **cadrage à sec**, avec ses jalons et son estimation propre (précédent : [`q-amorce-trixie.md`](q-amorce-trixie.md), ligne 39). Jalons à écrire : relevé de nodejs.org (`index.json`, sommes signées, clés des publieurs) sous accord nommé, verdict de Node.js amont au doc 04, choix de la ligne, essai de `build.mjs` sur cette ligne, voie d'entrée dans le chroot (`prefetch-deb` et racine) | **Non chiffré**. Rien n'est mesuré : ni la signature des archives de Node, ni la compatibilité de `build.mjs` avec une ligne plus récente, ni la forme de tâche. Déjà visible : `Build-Depends: nodejs` est à changer, alors que le dessin ne prévoyait qu'un `debian/changelog` propre ([`u24-dessin.md`](u24-dessin.md), ligne 50) ; le contenu du deb peut alors différer de celui des autres cibles. Ne sauve la cible que si mmdebstrap 1.4.3 n'est pas lui aussi « Risqué » |
| Retirer la cible | Ubuntu 24.04 sort de la matrice, avec ce motif. Le seuil de la 16 (« debian-12, ubuntu-24.04, alma-9, centos-stream-10 ; EL8 documenté », README racine, ligne 136) ne serait **pas tenu** pour cette cible : la 16 se clorait avec un écart sur son seuil (aucun précédent de même nature n'est vérifié ici). La suite passe à une cible rpm (AlmaLinux 9 ou Stream 10) | Rien à construire. Le cache `16/u24` (index de noble) peut être effacé, sur annonce |
| Laisser suspendue | Aucune décision de sortie maintenant ; la suite passe à une cible rpm, et Ubuntu revient plus tard | Le cache `16/u24` reste sur `/home` (28,2 Go libres, signalé le 10/12, non mesuré depuis) |

## Dépendance avec la question des outils

La recommandation de cette question **dépend** du verdict de mmdebstrap 1.4.3 de noble : si ce verdict est « Risqué », Node amont ne suffit plus. mmdebstrap sert à l'amorce **et** à la racine (dessin, ligne 13) ; ce qu'il faudrait changer de plus n'est pas évalué (l'amorce a été tranchée le 10/12 : « Garder ubuntu:24.04 (A) »).

**Ordre retenu** (relecture du conseiller) : la question de **mmdebstrap 1.4.3 de noble** d'abord, seule ([`verdict-u24-mmdebstrap.md`](verdict-u24-mmdebstrap.md)) ; cette sortie ensuite. sbuild (`main`, une correction dans `-updates`) ne conditionne pas la sortie : il se traitera plus tard, si la cible continue.

## Temps et règle des 2×

- **Borne haute calendaire de la 16** : du 04/12 à 22:00:45Z (réponse d'ouverture) au 10/12 à 22:43:15Z, soit 6 jours 0 h 42 min 30 s (144,7 h). Elle compte les nuits, les pauses et le chantier d'auto-amorçage (6 h 7 min 28 s, budget à part).
- **Ubuntu seule** : du 10/12 à 20:27:23Z (choix de la cible) à 22:43:15Z, soit 2 h 15 min 52 s.
- L'estimation est de 4 pw, le seuil des 2× de 8 pw. Le 10/12 ([`cible-suivante-question.md`](cible-suivante-question.md), section « Temps et règle des 2× »), j'avais écrit que les documents lus ne disent pas combien d'heures vaut une pw. **C'était inexact** : [`q-base-options.md`](q-base-options.md), ligne 57, prend une base de 40 h. Sur cette base, 4 pw font 160 h et 8 pw 320 h : la borne calendaire de 144,7 h, qui compte pourtant les nuits et les pauses, est **sous l'estimation**.

## Recommandation

Réponse sur mmdebstrap reçue : « À surveiller (Reco.) » (2026-12-10T22:51:06Z, [`verdict-u24-mmdebstrap.md`](verdict-u24-mmdebstrap.md)). Node amont reste donc une sortie possible.

**Recommandation : Node amont, en cadrage à sec.** Seule cette option garde ubuntu-24.04 dans le seuil de la 16 (README racine, ligne 136). La réponse ne lance rien : elle vaut l'écriture d'un cadrage (jalons, hôtes à nommer, estimation propre), puis une question par jalon. Le temps passé reste sous l'estimation (144,7 h de borne calendaire contre 160 h pour 4 pw, base de 40 h). Si le cadrage montre un prix trop haut, « Retirer la cible » reste ouvert ensuite.

« Retirer la cible » laisse le seuil non tenu sans avoir chiffré la voie qui le tient. « Laisser suspendue » ne décide rien, et garde le cache `16/u24` sur un `/home` à 28,2 Go libres (non remesuré).

## Relectures

- Relecture du conseiller faite **après** le commit `1dfc6c7e`. Retouches faites ensuite : ordre (mmdebstrap d'abord) ; base de 40 h par pw, lue dans `q-base-options.md` ; « retirer » lu comme clôture avec écart sur le seuil (README racine, ligne 136 ; comparaison avec les 04, 08b et 14 retirée, non vérifiée) ; prix de Node amont complété ; amorce non présentée comme suffisante.
- **Ces retouches ne sont pas relues** par le conseiller.
