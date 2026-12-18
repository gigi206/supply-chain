# Brique 16 : seuil des 2× franchi, décision avec le propriétaire

Écrite le 18/12/2026, à partir de 09:41:09Z (`date -u`), à la reprise après une interruption de la session. Règle du propriétaire : « Une brique qui dépasse 2× son estimation déclenche une décision avec moi. »

**Lectures locales seulement** : `chrono.tsv`, git et les caches. Ni réseau, ni `kubectl`, ni VM, ni Zot. L'état du cluster, des VM et de Zot **n'est pas relu depuis le 14/12**. L'hôte a redémarré le 15/12 (`uptime -s` : 16:05:14, heure locale), ce qui n'est pas relu plus loin. Les caches de la cible Ubuntu sont tous présents (`16/u24`, `u24-i`, `u24-l1`, `u24-be1`, `u24-be1b`, `u24-sb085`, `u24-t`), `test -d` seulement.

## La mesure

- **Estimation** : 4 pw, soit 160 h ; règle des 2× : 8 pw, soit 320 h (README, ligne 3).
- **Borne calendaire** depuis la réponse d'ouverture (2026-12-04T22:00:45Z) : **323,7 h** à 09:41:09Z le 18/12. **Le seuil est franchi depuis le 2026-12-18 à 06:00:45Z.** C'est la mesure annoncée au propriétaire depuis le 11/12.
- **Ce que la borne compte**, sans que rien n'en soit retranché ici :
  - **89,1 h sans aucun commit**, de 16:32:39Z le 14/12 (dernier commit, `8fccfdd4`) à la reprise ; sans ce trou, la borne vaudrait **234,5 h** ;
  - les nuits et les pauses ; le chrono a des lignes sur 7 jours seulement (04, 05, 07, 08, 10, 11 et 14/12) ;
  - le temps d'attente des réponses, par exemple **67,3 h** entre la question des voies (11/12 20:07:47Z) et sa réponse (14/12 15:27:52Z) ;
  - le chantier d'auto-amorçage, pourtant hors du budget de la 16 (README, ligne 118).
- **Unité** : l'estimation est en pw, donc en **effort** (160 h de travail), et la borne est une heure d'**horloge**. Le seuil est franchi par cette borne haute calendaire. L'effort réel, plus bas, n'est mesuré qu'en partie : le README (ligne 138) donne une borne haute de 6 h 32 min 5 s pour les seules plages du 04/12 et du 05/12, non tenue à jour ensuite.
- C'est au propriétaire de juger ce qui compte.

## Ce qui est fait, ce qui reste

**Seuil de la brique** (README racine, ligne 136) : « debian-12, ubuntu-24.04, alma-9, centos-stream-10 ; EL8 documenté ».

| Cible | État |
|---|---|
| debian-12 | **Faite**, de bout en bout : L1 à S, puis RV et VSA (`cd2174f3`), porte admise, poussée jusqu'à `696af0d2` |
| ubuntu-24.04 | Cadrage, relevé, santé (nodejs de noble « Risqué », sortie par Node amont), I, L1, BE1, BE1b, lecture de sbuild 0.85.7, prédictions de T, sonde H. **Arrêtée à T** : `snapshot.ubuntu.com` ne sert pas en HTTP. La question de la voie (port 443), présentée le 14/12 à 16:32:46Z, a été refusée sans réponse le 15/12 à 14:33:22Z (journal de la session, identifiant d'appel relié). Restent T, B, L2, P, D (avec BE2), Q, S et RV |
| alma-9, centos-stream-10 | Relevés de J1 et J2, grilles de verdict des amorces (J3) ; aucun jalon de construction |
| EL8 documenté | Non fait |

**Prix neuf d'Ubuntu** : un changement de politique du cluster est inévitable. La porte exige un `prefetch-deb` dans le cluster pour la fermeture de P, et `snapshot.ubuntu.com` n'est servi qu'en HTTPS ([question de la voie](u24-t-voie-question.md)). Le port 443 s'ouvrirait pour tous les pods `prefetch-deb`.

## Durées mesurées sur Debian 12 (base des extrapolations)

| Plage | Calendrier |
|---|---|
| Cycle entier, du cadrage (07/12 08:13:51Z) à l'arrêt de `sc-replay` (10/12 20:14:24Z) | **84,0 h**, sur 3 jours actifs (07, 08 et 10/12) |
| De T (07/12 12:29:35Z) à l'arrêt de `sc-replay` | **79,7 h** |
| De T à la fin de S (08/12 15:08:30Z) | 26,6 h |
| Sans aucune ligne au chrono, de la fin de S au début de RV (10/12 16:14:09Z) : attente du point 5 | 49,1 h |
| RV, de 16:14:09Z à 20:14:24Z le 10/12 | 4,0 h |
| Cadrage, relevé, santé et L1b, avant T (07/12 08:13:51Z à 12:29:35Z) | 4,3 h |
| Ubuntu, du choix de la cible (10/12 20:27:23Z) au dernier commit (14/12 16:32:39Z) | 92,1 h, sur 3 jours actifs, Node amont compris |

**Extrapolation, pas une mesure** :
- **Finir Ubuntu** (T à RV), calqué sur le T à RV de Debian 12 : environ **31 h de calendrier hors attente** (26,6 h + 4,0 h), environ **80 h avec** une attente comme celle du point 5. Ce n'est pas un plancher : la politique 443, le lot de certificats, la troisième tâche et Node s'y ajoutent, sans chiffre. La borne passerait vers **355 à 405 h**.
- **Toute la matrice** ajouterait deux cycles rpm. Calqués sur le cycle Debian (84 h chacun), sans tenir compte du fait que l'outillage rpm de la 05 et de la 14 n'est pas celui du deb, ils mènent la borne vers **575 h**, plus EL8 documenté.

## Options

| Option (libellé) | Contenu | Prix |
|---|---|---|
| **« Finir Ubuntu (Reco.) »** | Nouvelle borne pour la cible Ubuntu seule : environ 31 à 80 h de calendrier, extrapolées. Nouvelle décision avant toute cible rpm | La borne de la 16 passe vers 355 à 405 h. Oblige à trancher l'ouverture du port 443 pour **tous** les pods `prefetch-deb` (question suivante) |
| « Toute la matrice » | Nouvelle estimation pour Ubuntu, alma-9, centos-stream-10 et EL8, à écrire puis à faire valider | Borne vers 575 h et plus (extrapolation grossière) ; nouvelle estimation à justifier |
| « Clore avec réserves » | La 16 close maintenant : Debian 12 faite, Ubuntu arrêtée à T (notes et caches gardés), cibles rpm et EL8 non faites. **Seuil de la brique non atteint**, écrit tel quel | Matrice incomplète ; la reprise d'Ubuntu demandera de relire l'état du cluster et des caches |
| « Pas maintenant » | Rien n'est décidé ; la 16 reste ouverte, sans travail | Le dépassement court toujours |

## Recommandation

**« Finir Ubuntu (Reco.) »**, sous trois conditions écrites ici :
1. Elle repose sur une **extrapolation** (environ 31 à 80 h de calendrier), pas sur une mesure.
2. Elle n'engage pas le changement de politique : la question de la voie (port 443) suit, dans un second envoi.
3. Une nouvelle décision des 2× aura lieu avant toute cible rpm.

Raisons : le périmètre est borné à une cible, et une nouvelle décision a lieu avant toute cible rpm. Ce qui est fait pour Ubuntu correspond à l'avant-T de Debian 12, plus les écarts propres à noble (Node amont, BE1b, sbuild 0.85.7, prédictions de T) ; le gros du chemin (T à RV) reste à faire. Le cycle Debian 12 est mesuré jalon par jalon, et les caches de la cible sont tous présents. Clore maintenant laisserait ces mesures sans conclusion.

## Ce que lance la réponse

- « Finir Ubuntu » : la question de la voie de T, inchangée depuis `8fccfdd4`, est posée seule dans l'envoi suivant. Rien n'est lancé sur cette seule réponse.
- « Toute la matrice » : une estimation neuve est écrite à sec, puis soumise.
- « Clore avec réserves » : la clôture est rédigée à sec, puis soumise avant commit de la clôture.

## Réponse

**« Finir Ubuntu (Reco.) »** : question à 2026-12-18T09:45:50Z, réponse à 2026-12-18T10:09:50Z (journal de la session). Nouvelle borne pour la cible Ubuntu seule, extrapolée à 31 à 80 h de calendrier ; nouvelle décision des 2× avant toute cible rpm. La question de la voie de T suit, seule.

**Borne de la cible Ubuntu** (lecture de session, à confirmer par le propriétaire) : origine à la réponse, 2026-12-18T10:09:50Z ; **31 h** mènent au 2026-12-19T17:09:50Z et **80 h** au 2026-12-21T18:09:50Z (calcul python). Au-delà de 80 h sans fin de RV, nouvelle décision.

**Borne confirmée** par le propriétaire : « Confirmer la borne », le 2026-12-18 à 13:17:52Z (journal de la session).

## Relectures

- Cadrage relu par le conseiller avant l'écriture.
- Note et recommandation relues par le conseiller après `de3829d2` : « Finir Ubuntu » validée sous corrections (faits non lus retirés ou lus, décomposition des 79,7 h, unité pw contre horloge). Retouches de `16d8105e` relues ensuite par le conseiller, sans correction ; la question a été posée sur `16d8105e` avant cette relecture.
