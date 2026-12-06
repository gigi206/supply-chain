# Chantier d'auto-amorçage : estimation et jalons

Écrit le 05/12/2026, à partir de 20:09:18Z (« continue » du propriétaire, heure lue dans le journal de la session), après G1. **Préparation à sec** : lectures locales seulement (dépôt, graine gardée par G1, cache OCI de l'hôte). Aucune requête, ni Zot, ni pod, ni VM, ni signature. Le conseiller a relu le découpage **avant l'écriture** et demandé les lectures locales qui suivent. Rien n'est lancé : chaque jalon sera écrit, prédit et commité avant sa question. **Retouché** après la relecture du conseiller (après `9357c05f`) : témoin à amorce constante, comparaison de tous les paquets communs, paquets du constructeur dans le cache de l'hôte, précédent de l'étape 6 de la 07d, provenance de l'image de build face à la porte.

## Ce que le chantier doit produire

Le plan de sortie retenu le 05/12 (« Auto-amorçage (Reco.) », 12:03:18Z ; [`q-amorce-trixie.md`](../resultats/q-amorce-trixie.md)) : `sbuild-debian13` remplace l'amorce `debian:trixie-20261104-slim` (debuerreotype, « Risqué » le 09/12) dans ses rôles, puis se reconstruit depuis elle-même. D'ici la fin du chantier, après le 09/12, les seuls passages qui tirent l'amorce sont interdits (« Passages seuls (Reco.) », 12:04:12Z).

## Référence du critère de viabilité

`q-amorce-trixie.md` dit « même digest que la génération courante », écrit quand `749d746c` (builder de la 06) était encore cité. G1 a mesuré que `749d746c` n'est plus servi par Zot (404) : la seule génération servie et gardée est `627a3614`, bâtie par la tâche `construire-builder` **de la 07d** (bundle `ee7e49ac`, Go amont ajouté au chroot).

**Critère fixé ici** : la tâche `construire-builder` de la 07d, rejouée **avec la graine `627a3614` comme image à la place de l'amorce**, sur les mêmes entrées (instantané, InRelease, liste, `SOURCE_DATE_EPOCH`, archive Go), produit le manifeste `627a3614` ; à défaut, les couches racine (`999a0ae4…`) et chroot (`afb00709…`) sont comparées une à une. La variante de la 06 n'est pas rejouée : sa génération n'existe plus.

**Décision ouverte, non requalifiée** : l'amorce de Debian 12 et le plan de sortie d'Ubuntu de la 16 nomment `749d746c` ([`verdict-j3.md`](../resultats/verdict-j3.md)). Le passage à `627a3614` (même couche racine, Go amont en plus dans le chroot) revient au propriétaire.

## Lectures locales (E0)

Scripts [`e0-lectures.sh`](e0-lectures.sh) (journal [`e0-lectures.log`](e0-lectures.log), 2026-12-05T20:13:11Z) et [`e0-paquets.sh`](e0-paquets.sh) (journal [`e0-paquets.log`](e0-paquets.log), 2026-12-05T20:17:29Z) : couches lues en flux par `python3 -I`, sans extraction.

| | Graine `627a3614` (couche racine) | Amorce `7378260c` |
|---|---|---|
| `apt-helper` (rôle de `prefetch-deb`) | présent | présent |
| mmdebstrap | **1.5.7-1+deb13u1, installé** | absent (installé hors ligne par la tâche, `AMORCE_PAQUETS`) |
| apt, libapt-pkg7.0 | **3.0.3** | **3.0.4** |
| dpkg | 1.22.22 | 1.22.22 |
| sqv | 1.3.0-3+b2 | 1.3.0-3+b2 |
| gpgv | absent | absent |
| paquets installés | 166 | 78, tous présents dans la graine |
| paquets communs de version différente | 7 sur 78 : apt, libapt-pkg7.0, liblzma5, libpcre2-8-0, libssl3t64, openssl-provider-legacy, tzdata | les mêmes 7, chacun en version plus récente |
| tar, coreutils, perl-base, gzip | égaux | égaux |

Conséquences :

- `prefetch-deb` peut tourner dans la graine (`apt-helper` présent) : pas de date imposée de ce côté. Le témoin de V, lui, est daté (voir plus bas).
- Le script de `construire-builder` installe mmdebstrap par `apt-get install` des `.deb` de la liste. Dans la graine, il est déjà installé : l'étape devrait être sans effet si les versions sont égales, **non vérifié**. Si elle échoue, le script change, la tâche devient neuve et le jalon de viabilité grossit (voir la branche d'échec).
- **Sept paquets diffèrent**, dont apt (3.0.3 contre 3.0.4) et liblzma5 ; tar, coreutils, perl-base, gzip et dpkg sont égaux. Que l'apt de l'image qui lance mmdebstrap pèse sur le contenu des couches n'est **pas mesuré**. Un digest différent est plausible ; la confiance de la prédiction de viabilité sera **moyenne**.
- **Second vérificateur OpenPGP** : les deux images ont `sqv` 1.3.0 et pas de `gpgv`. La distinction qui disparaît est celle d'apt (3.0.4 contre 3.0.3), pas celle des vérificateurs.
- **Cascade** : 32 fichiers du dépôt citent le digest entier de l'amorce (05 : 4, 06 : 11, 07d : 9, 08 : 4, 09 : 4), dont **3 tâches signées** (`construire-builder` de la 06 et de la 07d, `prefetch-deb`) et **12 scripts**. D'autres le citent par son préfixe de 8 caractères seulement, dont `rejeu-bloc.sh`, le banc B5 et `o2-releve.sh` : 80 fichiers en tout, notes comprises, hors de ce dossier (`grep -rl 7378260c poc docs`, le 05/12, hors E0). Une partie est historique (résultats des 05 et 06) et ne changera pas : le tri est un poste de C.
- **Instantané** : sur les 199 paquets de la liste du constructeur (06, `builder/paquets.txt`), le cache de l'hôte en garde **131 à sha256 égal** (bancs des 06 et 07d) ; **68 manquent** (dont apt, gnupg, sbuild, sqv). Rejouer mmdebstrap demande donc un `prefetch-deb` depuis `snapshot.debian.org`, par la sortie du cluster : **un hôte externe** en plus des pods.
- **Provenance de l'image de build** : la porte ne la juge pas (`porte.rego` de la 08, lignes 87 et 88, dette inscrite au README de la 06). Après un rejeu de zéro, la graine restaurée gardera une provenance signée par une clé de Chains périmée : limite à écrire en C, sans effet sur la porte en service.

## Jalons

| N° | Jalon | Accords demandés | Tire l'amorce ? | Estimé |
|---|---|---|---|---|
| G1 | Graine gardée hors de Zot | lecture anonyme de Zot | non | 1,5 h (**fait**, 16 min 14 s) |
| E0 | Estimation, lectures locales | aucun | non | 1 h |
| V | **Viabilité** : pods d'essai de `prefetch-deb` et de `construire-builder` de la 07d avec la graine pour image (`preparer-builder` garde la sienne, il ne cite pas l'amorce), mmdebstrap rejoué en entier, sans signature, sans écriture dans Zot ; digest comparé à `627a3614` | pods ; `snapshot.debian.org` depuis le cluster ; lecture anonyme de Zot (graine, archive Go) | non | 5 h (**fait** le 05/12, critère tenu : [`v-predictions.md`](v-predictions.md) ; de 20:20:13Z à 21:01:02Z, 40 min 49 s) |
| V0 | **Témoin à amorce constante**, au choix du propriétaire : le même banc avec l'amorce pour image. Il dit si le banc reproduit la tâche (`627a3614` attendu) ; sans lui, un digest différent en V ne distingue pas « banc différent de la tâche » de « graine différente de l'amorce » | pods ; `snapshot.debian.org` | **oui** : à faire **au plus tard le 09/12**, sinon interdit | 1,5 h (**non joué** : V a produit `627a3614`, accord « V, V0 si écart ») |
| O | Second vérificateur OpenPGP (07d, 09) : question au propriétaire, à sec | réponse du propriétaire | non | 1 h (**fait** le 05/12, « Graine (Reco.) » : [`o-question.md`](o-question.md) ; de 21:06:21Z à la réponse, 21:18:03Z, 11 min 42 s) |
| C | **Cascade** : tri des fichiers ; tâches rendues avec la graine, signées, bundles dans Zot ; liste revue de la 08 ; pipelines `builder-sbuild` et `prefetch-deb-sample-app` re-signées (la seconde ajoutée par le cadrage) ; fermeture rejouée (C6) ; banc B5 et `rejeu-bloc.sh` ; bloc 06 du rejeu (B1) restaurant la graine au lieu de copier l'amorce, essayé dans un Zot jetable. Ordre retenu : C1, C2, C3, C6, R, puis C4 et C5 en un commit et une pose ([`c-cadrage.md`](c-cadrage.md)) | signatures ; écritures dans Zot ; revue de la liste de la 08 par le propriétaire ; une pose de la liste | non | 10 h, **12 h** après le cadrage (« Retirer, rejouer », 21:47:02Z) |
| R | Reconstruction signée : PipelineRun `builder-sbuild` avec la graine ; provenance (la graine remplace l'amorce dans `resolvedDependencies`) vérifiée par cosign | PipelineRun ; écriture dans Zot | non | 2 h (**fait** le 06/12, `627a3614` reproduite : [`r-predictions.md`](r-predictions.md) ; 23 min 21 s) |
| Z | Clôture : doc 04 (rôles de l'amorce retirés, interdit levé), docs/03, README de la 16, `q-amorce-trixie.md`, ADR concernés relus | décision de clôture | non | 1,5 h |
| | **Total** | | | **22 h** ; **24 h** après le cadrage de C |

Seul V0 tire l'amorce : il est **daté** (au plus tard le 09/12) ; s'il n'est pas retenu, son absence est une **limite écrite** de V. Les autres jalons sont permis après le 09/12. En revanche, **d'ici la fin de C**, `prefetch-deb` et `construire-builder` en service gardent l'amorce pour image. Après le 09/12, toute construction deb et le bloc 06 du rejeu de zéro restent donc suspendus jusqu'à C (prix déjà écrit dans `q-amorce-trixie.md`, question 7).

Les jalons après G1 portent des lettres (V, O, C, R, Z) : les libellés G2 à G6 sont déjà pris par les prédictions de G1 ([`g1-predictions.md`](g1-predictions.md)).

## Branche d'échec de V

Si le digest diffère (couches comparées une à une, `dpkg/status` comparé paquet par paquet), le critère n'est **pas tenu**. Cela déclenche une **décision du propriétaire**, pas une rallonge silencieuse. Options à préparer à ce moment, par exemple :

- accepter une génération 1 différente comme nouvelle base, différences relevées et bornées ;
- revenir aux options 2 (pondération limitée au digest figé) ou 3 (attendre une release) de `q-amorce-trixie.md` ;
- chercher la cause (sept paquets de version différente, ordre des paquets), dans une fourchette de 2 à 6 h hors de ce total. Après le 09/12, toute recherche qui rejoue l'amorce est interdite : sans V0, la cause ne pourra plus être isolée de ce côté.

## Calibrage

- Précédents mesurés : G1 a pris 16 min 14 s pour 1,5 h estimée ; le chantier du rejeu de zéro, 5 h 41 min 06 s d'effort pour 22 h estimées ([`rejeu-go-amont-etat.md`](../../08-trust-plane/resultats/rejeu-go-amont-etat.md), ligne 262). **Les deux précédents sont sous le quart de leur estimation.** Je ne corrige pas les chiffres ci-dessus à la baisse : V a une issue non mesurée, et C touche quatre briques et trois tâches signées.
- Référence de C et R, par les dates de commit du 26/11 (**bornes basses**, pas des durées : le travail précède le premier commit) : l'étape 4 de la 07d (une tâche essayée en pod, signée, bundle poussé), de `f96c62ba` (16:22:41Z) à `a7bb07e5` (17:07:04Z) ; l'étape 5 (pipeline signée, PipelineRun, provenance), de `42963c5e` (18:55:10Z) à `b1d73def` (20:02:18Z) ; **l'étape 6, la plus proche de C** (épingles de la chaîne deb re-signées sur un nouveau digest, porte jouée), de `5a1fece6` (20:17:56Z) à `383406af` (21:53:54Z), 28 commits. C en compte environ trois fois plus (deux tâches et une pipeline, plus les scripts du rejeu et de la 09).
- Les heures ne sont pas converties en pw : comme pour le chantier du rejeu, l'estimation et le seuil restent en heures.

## Règle des 2×

Seuil propre au chantier : **44 h** (47 h si V0 est retenu), hors du budget de la 16 (4 pw, seuil 8 pw). Au-delà, décision avec le propriétaire. Cumul consommé à l'écriture : G1, 16 min 14 s ; E0, à partir de 20:09:18Z ([`chrono.tsv`](chrono.tsv)). Après V (05/12, 21:01:02Z) : G1, 16 min 14 s ; E0 et V, de 20:09:18Z à 21:01:02Z, soit 51 min 44 s ; 1 h 7 min 58 s en tout, contre 7,5 h estimées pour G1, E0 et V. Après O (05/12, réponse à 21:18:03Z) : O, de 21:06:21Z à 21:18:03Z, soit 11 min 42 s ; **1 h 19 min 40 s** en tout, contre 8,5 h estimées pour G1, E0, V et O. Après le cadrage de C (05/12, réponse 3 à 22:01:11Z) : C, de 21:22:54Z à 22:01:11Z, soit 38 min 17 s ; **1 h 57 min 57 s** en tout. Après C1 (05/12, fin du passage à 22:29:34Z) : C1, de 22:07:45Z à 22:29:34Z, soit 21 min 49 s ; **2 h 19 min 46 s** en tout. Après C2 (05/12, fin des bundles à 23:09:16Z, heure du fichier journal) : C2, de 22:36:45Z à 23:09:16Z, soit 32 min 31 s ; **2 h 52 min 17 s** en tout. Après C3 (06/12, fin des bundles à 16:41:32Z) : C3 en deux segments, la pause entre la question et la réponse étant exclue (17 h 8 min 44 s), de 23:18:35Z à 23:25:21Z (05/12) puis de 16:34:05Z à 16:41:32Z (06/12), soit 14 min 13 s ; **3 h 6 min 30 s** en tout. Lectures du disque de sc-stockage (06/12, réponse « Grafana d'abord » à 17:20:52Z, jusqu'à la fin de la consignation à 17:29:26Z) : 8 min 34 s ; **3 h 15 min 4 s** en tout. Le premier relevé de la courbe du disque, après C3 (lecture à 16:46:07Z), n'est compté ni dans C3 (arrêté à la fin des bundles, 16:41:32Z) ni ici. Lecture par ssh (réponse « ssh en lecture » à 17:30:20Z, jusqu'à la fin de la consignation à 17:33:20Z) : 3 min 0 s ; **3 h 18 min 4 s** en tout. Retrait des deux images laissées par la 15 (réponse « Retirer les 2 images » à 17:37:16Z, jusqu'à la fin de la consignation à 17:51:18Z) : 14 min 2 s ; **3 h 32 min 6 s** en tout. Ce reste de la 15 est compté dans le cumul de ce chantier, qui l'a trouvé. Après C6 (06/12, fin de la consignation à 20:01:11Z) : C6 en deux segments, la pause entre la question et la réponse étant exclue, de 19:35:31Z à 19:45:03Z puis de 19:46:07Z à 20:01:11Z, soit 24 min 36 s ; **3 h 56 min 42 s** en tout. Après R (06/12, fin de la consignation à 20:44:21Z) : R en deux segments, la pause entre la question et la réponse étant exclue, de 20:19:45Z à 20:27:49Z puis de 20:29:04Z à 20:44:21Z, soit 23 min 21 s ; **4 h 20 min 3 s** en tout. Après C4 et C5 sans pose ni OpenPGP (06/12, fin de la consignation à 21:36:02Z) : banc et application en deux segments, la pause entre la question et la réponse étant exclue, de 20:48:23Z à 21:24:04Z puis de 21:25:45Z à 21:36:02Z, soit 45 min 58 s ; **5 h 6 min 1 s** en tout. Après la pose de la liste (06/12, fin de la consignation à 22:31:38Z) : préparation, script, banc, pose et consignation en deux segments, la pause entre la question et la réponse étant exclue, de 21:45:16Z à 21:53:10Z (7 min 54 s) puis de 22:21:04Z à 22:31:38Z (10 min 34 s), soit 18 min 28 s ; **5 h 24 min 29 s** en tout. Après OpenPGP (06/12, fin de la consignation à 23:08:42Z) : prédictions, banc, `repetition`, lectures après coup et second commit en trois segments, les pauses entre questions et réponses étant exclues, de 22:36:39Z à 22:55:22Z (18 min 43 s), de 22:55:40Z à 23:07:46Z (12 min 6 s) puis de 23:07:55Z à 23:08:42Z (0 min 47 s), soit 31 min 36 s ; **5 h 56 min 5 s** en tout. Ces chiffres sont ceux de la session : **non validés** par le propriétaire.

## Portée

Cette estimation ne vaut ni pod, ni requête, ni signature, ni écriture dans Zot, ni modification des 06, 07d, 08 et 09. Le jalon suivant était V : **fait le 05/12**, critère tenu ([`v-predictions.md`](v-predictions.md)), V0 non joué. Le total reste 22 h et le seuil 44 h (V0 n'étant pas joué, les chiffres « avec V0 » ne s'appliquent plus). O est **fait le 05/12** : le second passage de vérification se fera dans la graine (« Graine (Reco.) », 21:18:03Z), mise en œuvre en C. Le rôle d'O2 (racine de signature de la 09 bâtie depuis l'amorce) est ajouté au tri de C. C est **cadré le 05/12** ([`c-cadrage.md`](c-cadrage.md)) : C passe à 12 h, le total à 24 h ; le seuil reste 44 h. Comme C4 et C5 viennent après R, `prefetch-deb` et `construire-builder` en service gardent l'amorce pour image jusque-là. **Ce qui reste suspendu** :
  - le rejeu de zéro, jusqu'à C5, après R ;
  - une nouvelle fermeture deb, jusqu'à C3 et C6 ;
  - une reconstruction du builder, jusqu'à R.
  Une construction deb sur la fermeture et le builder en service ne tire pas l'amorce : `construire-deb` a pour image le builder (`taches.yml`). C1 est **fait le 05/12** ([`c1-predictions.md`](c1-predictions.md), 0 écart) : la graine est servie sous `plateforme/graines/sbuild-debian13` avec son `.sig` et son `.att`, vérifiés par cosign à ce chemin. C2 est **fait le 05/12** ([`c2-predictions.md`](c2-predictions.md), 0 écart) : deux tâches signées avec la graine pour image, bundles `tekton/tasks/prefetch-deb@0af5fd86…` et `tekton/tasks/construire-builder@4a50d537…`. C3 est **fait le 06/12** ([`c3-predictions.md`](c3-predictions.md), 0 écart) : `builder-sbuild` et `prefetch-deb-sample-app` re-signées avec les tâches de C2, bundles `tekton/pipelines/builder-sbuild@4e91e6d9…` et `tekton/pipelines/prefetch-deb-sample-app@5cdee245…` (étiquette `16`). C6 est **fait le 06/12** ([`c6-predictions.md`](c6-predictions.md), 1 écart de prédiction) : la nouvelle pipeline de fermeture redonne `e47f8719`. R est **fait le 06/12** ([`r-predictions.md`](r-predictions.md), 0 écart) : la nouvelle pipeline `builder-sbuild` reconstruit la graine `627a3614` au bit près ; les deux conditions du retrait des anciennes tâches sont remplies. C4 et C5 sont **appliqués dans le dépôt le 06/12** ([`c45-predictions.md`](c45-predictions.md), `c1342317`), sans OpenPGP, qui est découplé. La pose est faite le 06/12 ([`pose-predictions.md`](pose-predictions.md)), OpenPGP aussi ([`openpgp-predictions.md`](openpgp-predictions.md)) ; reste Z.
