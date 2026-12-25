# Brique 16, Ubuntu 24.04 : grille du verdict de `dumb-init` au doc 04

Écrite le 25/12/2026, après le [relevé](u24-dumb-init-predictions.md) (« Lancer relevé (Reco.) »). Modèles : [nodejs de noble](verdict-u24-nodejs.md) et [mmdebstrap de noble](verdict-u24-mmdebstrap.md).

## Objet

`dumb-init` 1.2.5-3, dans `noble/universe` seulement ; amont `Yelp/dumb-init`. sbuild 0.85.7 l'installe à chaque construction en mode `unshare` et lance la compilation sous lui (PID 1 de l'espace de build). Il n'est pas livré dans le deb. Il est sur le **chemin critique** de la cible Ubuntu 24.04, et d'elle seule : sbuild 0.89.3, employé pour trixie et bookworm, ne le cite plus, et le build réel de bookworm a tenu sur une fermeture close de 167 paquets qui ne le contient pas (D-10, D-12, [`d12-d-banc.log`](d12-d-banc.log)).

**Rien n'en a encore été employé** : 0 ligne `dumb-init` dans les listes de l'amorce, de la racine et du chroot de noble. L'image publiée par B ne le contient donc pas. Il n'entre qu'au verrou de L2.

## Grille

| Critère (doc 04, §1) | Mesure du 25/12/2026 | Lecture |
|---|---|---|
| Release ≤ 6 mois ; « Risqué » au-delà de 12 mois | v1.2.5 du 2021-02-02, **2 151 jours**. Aucune ligne parallèle parmi les 5 dernières releases | **cas « Risqué » réalisé à la lettre, pour le projet entier** |
| Commits sur 90 jours | 0 sur la branche par défaut ; un seul depuis décembre 2022 (2026-04-02, un workflow). Le dernier *push* du dépôt est plus récent (**2026-11-02**) : sa branche n'est pas lue, et ce n'est pas une release | non rempli |
| Au moins 3 contributeurs actifs, 2 employeurs | 1 auteur en 2026, aucun de 2023 à 2025 ; employeurs non lus | non rempli |
| Processus de sécurité | Scorecard `Security-Policy` 0 ; aucun avis publié (ce n'est pas une preuve d'absence de faille) | non rempli |
| Releases signées, provenance | 0 fichier de signature ou de provenance sur les cinq dernières (compté sur les noms de fichiers) ; `Signed-Releases` 0 | non rempli |
| Scorecard ≥ 6 | **3,1** (2026-11-30), `Maintained` 0 | non rempli |
| Projet archivé | non | cas non réalisé |
| Compromission | non recherchée | non établi |
| Corrections de la distribution | aucune version dans `-updates`, `-security` ni `-backports`, à T | **pondération absente**, comme pour nodejs |

## Précédents

- **nodejs de noble** (10/12) : même cas, 623 jours, même absence de correction : « Risqué → interdit ».
- **dnf 4** (18/11) : même cas, un peu plus de 12 mois, levé en « À surveiller » par décision du propriétaire. La distribution le corrigeait (3 mises à jour en 12 mois). Rien de tel ici.
- **mmdebstrap de noble** (10/12) : « À surveiller », parce que l'amont publiait encore. Ce n'est pas le cas ici.

## Ce qui plaide pour une exception

- C'est un petit programme (paquet de 13 626 octets, dépendant de la seule libc), au rôle étroit : relayer les signaux et recueillir les processus orphelins. Son silence peut être celui d'un outil fini. C'est un **jugement**, pas une mesure.
- **Adoption** : 7 321 étoiles GitHub, et des paquets dans Debian 13 et Ubuntu 24.04. Le doc 04 (§1) admet que l'adoption et la criticité pondèrent le verdict ; ici, la criticité est haute.
- Le dépôt n'est pas archivé, et il a reçu un *push* en novembre 2026.
- sbuild l'a lui-même choisi, puis ne le cite plus en 0.89.3. La raison n'est pas lue.
- Le garder évite de refaire T et B.

## Options

| Option | Effet |
|---|---|
| **« Risqué (Reco.) »** | Interdit. Le verrou de L2 ne sert pas tel quel, et la racine de construction publiée par B ne peut plus construire le deb en mode `unshare`. Ubuntu 24.04 est **suspendue** jusqu'au choix de la sortie, posé dans un envoi à part |
| **« À surveiller »** | Exception explicite du propriétaire, comme pour dnf 4, mais sans correction de la distribution pour l'appuyer. P peut commencer. Retour à « Risqué » si une faille de `dumb-init` est publiée, ou si le dépôt est archivé. Plan de sortie à inscrire : un sbuild qui ne le demande pas |
| **« Sans entrée »** | Par le §1 du doc 04 (outil de distribution sous le processus de sécurité de la distribution). Mais ce processus **n'est pas établi** pour `universe`, et ce paquet n'y a reçu aucune correction. L'âge de la dernière release ne serait écrit nulle part au doc 04. P peut commencer |

**Recommandation : « Risqué »**. Le critère est réalisé à la lettre, sans la pondération qui avait sauvé dnf 4, et la règle du propriétaire interdit le « Risqué ». Le même raisonnement a écarté nodejs de noble ; le lever ici, parce que la sortie coûte cher, ne serait pas cohérent.

## Sorties possibles si « Risqué » (aucune éprouvée, aucune proposée ici)

| Sortie | Ce qu'on en sait |
|---|---|
| sbuild 0.89.3 : racine trixie de la graine et chroot noble, comme pour Debian 12 | ne demande pas `dumb-init` (lu, et mesuré au build de bookworm). Demande de rouvrir la « graine pour noble », refusée le 10/12 ; `dumb-init` serait le **fait mesuré** qui manquait alors. T et B à refaire |
| sbuild 0.88.3 de `noble-backports` | présence de `dumb-init` **non établie** ; poche écartée le 10/12 ; T et B à refaire |
| sbuild 0.85.10 de `noble-updates` | devrait le demander aussi (déduit du changelog) : ne règle rien |
| Un autre mode de chroot que `unshare` | la dépendance n'est ajoutée que dans ce mode ; effet sur le pod non évalué |
| Retirer la cible | aucune construction de plus |

La recommandation sur la sortie se prépare après la réponse, avec son prix.

## Inscription prévue

En additif, sans ligne insérée, avec l'heure de la réponse :

| Réponse | Emplacement au doc 04 |
|---|---|
| Risqué | additif à la ligne 155 |
| Sans entrée | aucun ; décision consignée ici, dans docs/03 et le README |
| À surveiller | additif à la ligne 153 (« À surveiller, chemin critique », brique 16) et plan de sortie en ligne 211 (« sbuild / mmdebstrap ») |

## Statut

Répondue : « 1 », verbatim, soit « Risqué (Reco.) », à 2026-12-25T20:04:03Z (question posée à 19:56:21Z, répétée à 20:01:13Z et à 20:03:38Z après une demande d'explication du propriétaire). Inscrit au doc 04 en additif à la ligne 155. La cible Ubuntu 24.04 est **suspendue** jusqu'au choix de la sortie, posé à part.

## Relectures

Le conseiller a relu le résultat et cette grille sur `8d89ba67`. Retouches faites ensuite, **non relues** : date du dernier *push*, adoption, option « Sans entrée », emploi nul à ce jour, mesure de bookworm, emplacement de l'additif.
