# Chantier d'auto-amorçage : estimation et jalons

Écrit le 05/12/2026, à partir de 20:09:18Z (« continue » du propriétaire, heure lue dans le journal de la session), après G1. **Préparation à sec** : lectures locales seulement (dépôt, graine gardée par G1, cache OCI de l'hôte). Aucune requête, ni Zot, ni pod, ni VM, ni signature. Le conseiller a relu le découpage **avant l'écriture** et demandé les lectures locales qui suivent. Rien n'est lancé : chaque jalon sera écrit, prédit et commité avant sa question.

## Ce que le chantier doit produire

Le plan de sortie retenu le 05/12 (« Auto-amorçage (Reco.) », 12:03:18Z ; [`q-amorce-trixie.md`](../resultats/q-amorce-trixie.md)) : `sbuild-debian13` remplace l'amorce `debian:trixie-20261104-slim` (debuerreotype, « Risqué » le 09/12) dans ses rôles, puis se reconstruit depuis elle-même. D'ici la fin du chantier, après le 09/12, les seuls passages qui tirent l'amorce sont interdits (« Passages seuls (Reco.) », 12:04:12Z).

## Référence du critère de viabilité

`q-amorce-trixie.md` dit « même digest que la génération courante », écrit quand `749d746c` (builder de la 06) était encore cité. G1 a mesuré que `749d746c` n'est plus servi par Zot (404) : la seule génération servie et gardée est `627a3614`, bâtie par la tâche `construire-builder` **de la 07d** (bundle `ee7e49ac`, Go amont ajouté au chroot).

**Critère fixé ici** : la tâche `construire-builder` de la 07d, rejouée **avec la graine `627a3614` comme image à la place de l'amorce**, sur les mêmes entrées (instantané, InRelease, liste, `SOURCE_DATE_EPOCH`, archive Go), produit le manifeste `627a3614` ; à défaut, les couches racine (`999a0ae4…`) et chroot (`afb00709…`) sont comparées une à une. La variante de la 06 n'est pas rejouée : sa génération n'existe plus.

**Décision ouverte, non requalifiée** : l'amorce de Debian 12 et le plan de sortie d'Ubuntu de la 16 nomment `749d746c` ([`verdict-j3.md`](../resultats/verdict-j3.md)). Le passage à `627a3614` (même couche racine, Go amont en plus dans le chroot) revient au propriétaire.

## Lectures locales (E0)

Script [`e0-lectures.sh`](e0-lectures.sh), journal [`e0-lectures.log`](e0-lectures.log) (2026-12-05T20:13:11Z) : couches lues en flux par `python3 -I`, sans extraction.

| | Graine `627a3614` (couche racine) | Amorce `7378260c` |
|---|---|---|
| `apt-helper` (rôle de `prefetch-deb`) | présent | présent |
| mmdebstrap | **1.5.7-1+deb13u1, installé** | absent (installé hors ligne par la tâche, `AMORCE_PAQUETS`) |
| apt, libapt-pkg7.0 | **3.0.3** | **3.0.4** |
| dpkg | 1.22.22 | 1.22.22 |
| sqv | 1.3.0-3+b2 | 1.3.0-3+b2 |
| gpgv | absent | absent |
| paquets installés | 166 | 78 |

Conséquences :

- `prefetch-deb` peut tourner dans la graine (`apt-helper` présent) : **pas de jalon daté** de ce côté.
- Le script de `construire-builder` installe mmdebstrap par `apt-get install` des `.deb` de la liste. Dans la graine, il est déjà installé : l'étape devrait être sans effet si les versions sont égales, **non vérifié**. Si elle échoue, le script change, la tâche devient neuve et le jalon de viabilité grossit (voir la branche d'échec).
- **apt diffère** (3.0.3 contre 3.0.4) : c'est l'apt de l'hôte de mmdebstrap qui résout et télécharge. Un digest différent est plausible ; la confiance de la prédiction de viabilité sera **moyenne**.
- **Second vérificateur OpenPGP** : les deux images ont `sqv` 1.3.0 et pas de `gpgv`. La distinction qui disparaît est celle d'apt (3.0.4 contre 3.0.3), pas celle des vérificateurs.
- **Cascade** : 32 fichiers du dépôt citent le digest entier de l'amorce (05 : 4, 06 : 11, 07d : 9, 08 : 4, 09 : 4), dont **3 tâches signées** (`construire-builder` de la 06 et de la 07d, `prefetch-deb`) et **12 scripts**. D'autres le citent par son préfixe de 8 caractères seulement, dont `rejeu-bloc.sh`, le banc B5 et `o2-releve.sh` : 80 fichiers en tout, notes comprises, hors de ce dossier (`grep -rl 7378260c poc docs`, le 05/12, hors E0). Une partie est historique (résultats des 05 et 06) et ne changera pas : le tri est un poste de C.
- **Instantané** : l'hôte ne garde que l'InRelease et le `Packages.xz` du miroir ([`rejeu-entrees.sh`](../../06-deb-sbuild/rejeu-entrees.sh)), pas les `.deb`. Rejouer mmdebstrap demande un `prefetch-deb` depuis `snapshot.debian.org`, par la sortie du cluster : **un hôte externe** en plus du pod.

## Jalons

| N° | Jalon | Accords demandés | Tire l'amorce ? | Estimé |
|---|---|---|---|---|
| G1 | Graine gardée hors de Zot | lecture anonyme de Zot | non | 1,5 h (**fait**, 16 min 14 s) |
| E0 | Estimation, lectures locales | aucun | non | 1 h |
| V | **Viabilité** : pods d'essai (`prefetch-deb`, `preparer-builder`, `construire-builder` de la 07d) avec la graine pour image, sans signature, sans écriture dans Zot ; digest comparé à `627a3614` | pods ; `snapshot.debian.org` depuis le cluster ; lecture anonyme de Zot (graine, archive Go) | non | 5 h |
| O | Second vérificateur OpenPGP (07d, 09) : question au propriétaire, à sec | réponse du propriétaire | non | 1 h |
| C | **Cascade** : tri des fichiers ; tâches rendues avec la graine, signées, bundles dans Zot ; liste revue de la 08 ; pipeline `builder-sbuild` re-signée ; banc B5 et `rejeu-bloc.sh` ; bloc 06 du rejeu (B1) restaurant la graine au lieu de copier l'amorce, essayé dans un Zot jetable | signatures ; écritures dans Zot ; revue de la liste de la 08 par le propriétaire | non | 10 h |
| R | Reconstruction signée : PipelineRun `builder-sbuild` avec la graine ; provenance (la graine remplace l'amorce dans `resolvedDependencies`) vérifiée par cosign | PipelineRun ; écriture dans Zot | non | 2 h |
| Z | Clôture : doc 04 (rôles de l'amorce retirés, interdit levé), docs/03, README de la 16, `q-amorce-trixie.md`, ADR concernés relus | décision de clôture | non | 1,5 h |
| | **Total** | | | **22 h** |

Aucun jalon ne tire l'amorce : tous sont permis après le 09/12. En revanche, **d'ici la fin de C**, `prefetch-deb` et `construire-builder` en service gardent l'amorce pour image. Après le 09/12, toute construction deb et le bloc 06 du rejeu de zéro restent donc suspendus jusqu'à C (prix déjà écrit dans `q-amorce-trixie.md`, question 7).

Les jalons après G1 portent des lettres (V, O, C, R, Z) : les libellés G2 à G6 sont déjà pris par les prédictions de G1 ([`g1-predictions.md`](g1-predictions.md)).

## Branche d'échec de V

Si le digest diffère (couches comparées une à une, `dpkg/status` comparé paquet par paquet), le critère n'est **pas tenu**. Cela déclenche une **décision du propriétaire**, pas une rallonge silencieuse. Options à préparer à ce moment, par exemple :

- accepter une génération 1 différente comme nouvelle base, différences relevées et bornées ;
- revenir aux options 2 (pondération limitée au digest figé) ou 3 (attendre une release) de `q-amorce-trixie.md` ;
- chercher la cause (apt 3.0.3 contre 3.0.4, ordre des paquets), dans une fourchette de 2 à 6 h hors de ce total.

## Calibrage

- Précédents mesurés : G1 a pris 16 min 14 s pour 1,5 h estimée ; le chantier du rejeu de zéro, 5 h 41 min 06 s d'effort pour 22 h estimées ([`rejeu-go-amont-etat.md`](../../08-trust-plane/resultats/rejeu-go-amont-etat.md), ligne 262). **Les deux précédents sont sous le quart de leur estimation.** Je ne corrige pas les chiffres ci-dessus à la baisse : V a une issue non mesurée, et C touche quatre briques et trois tâches signées.
- Référence de C et R : l'étape 4 de la 07d (une tâche essayée en pod, signée, bundle poussé) tient entre les commits `f96c62ba` (17:22:41+01:00) et `a7bb07e5` (18:07:04+01:00) du 26/11 ; l'étape 5 (pipeline signée, PipelineRun, provenance) entre `42963c5e` (19:55:10+01:00) et `b1d73def` (21:02:18+01:00). C en compte environ trois fois plus (deux tâches et une pipeline, plus les scripts du rejeu et de la 09).
- Les heures ne sont pas converties en pw : comme pour le chantier du rejeu, l'estimation et le seuil restent en heures.

## Règle des 2×

Seuil propre au chantier : **44 h**, hors du budget de la 16 (4 pw, seuil 8 pw). Au-delà, décision avec le propriétaire. Cumul consommé à l'écriture : G1, 16 min 14 s ; E0, à partir de 20:09:18Z ([`chrono.tsv`](chrono.tsv)).

## Portée

Cette estimation ne vaut ni pod, ni requête, ni signature, ni écriture dans Zot, ni modification des 06, 07d, 08 et 09. Le jalon suivant est V : prédictions écrites et commitées avant sa question, qui nommera les pods, l'hôte et les lectures de Zot.
