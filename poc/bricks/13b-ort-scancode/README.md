# Brique 13b : ORT + ScanCode (ouverte le 03/12/2026, J1 fait, en attente depuis le 03/12/2026)

Seuil (README racine, ligne 132) : « 0 egress hors plateforme ; précision et rappel ≥ 95 % (avec un référent juridique) ». Estimation : 3 pw (règle des 2× : 6 pw).

## En attente (03/12/2026)

« on verra pour les licences plus tard, ce n'est pas la priorité », verbatim : réponse libre du propriétaire, à 2026-12-03T19:37:16Z, à la question « Quelle unité compte-t-on pour précision et rappel dans la 13b (point 2) ? » (choix proposés : expression par composant, licence par composant, licence par fichier, plus tard ; sans recommandation). La brique est mise en attente, ni close ni abandonnée. Ce qui est acquis : cadrage, J1, point 1 (le propriétaire est le référent juridique), corpus du point 2. Restent ouverts : l'unité, la liste des images d'outils, l'agrégation, et les points 3 à 8. Rien n'est installé ; aucune ressource n'est laissée en place (cache de J1 effacé).

## Ouverture

Ouverte le 03/12/2026 sur « 13b (ORT + ScanCode) », verbatim. C'est la réponse du propriétaire, à 2026-12-03T17:48:42Z (heure du message dans le journal de la session, tronquée à la seconde), à la question « Quelle brique de 2c ouvre-t-on, en cadrage à sec seulement ? ». Choix proposés : 13b, 15, 16 et 17, sans recommandation, faute de mesure qui les départage.

Cette réponse choisit la brique et un **cadrage à sec**, rien de plus. Elle ne vaut :

- ni téléchargement, ni requête externe ;
- ni installation ;
- ni pod, ni Job dans le cluster ;
- ni signature ;
- ni écriture dans le vrai Zot ;
- ni mise en service.

Elle ne tranche aucun des points ouverts plus bas.

Le temps passé est relevé dans [`chrono.tsv`](resultats/chrono.tsv), pour que la règle des 2× puisse être jugée.

## Le seuil à la lettre, face à l'existant (lu, non mesuré ici)

| Seuil | État lu sur cette branche | Source |
|---|---|---|
| ORT et ScanCode (nom de la brique) | **Employés nulle part.** Aucun dossier, aucune tâche mise, aucune ligne dans `mise.toml` pour ORT, ScanCode ou un runtime Java ; hors de la 13a et de la 13b, seule la liste de santé `tools/health/projects.tsv` les nomme. La chaîne de licences en place est celle de la 13a : SBOM de Syft hors réseau, puis verdict de [`licences.py`](../13a-licences/licences.py) avec [`policy.json`](../13a-licences/policy.json). Le doc 00 retient ORT « en tâche Tekton de confiance » et ScanCode « comme scanner d'ORT » | [doc 00](../../../docs/00-etude-existant.md), lignes 293 et 294 ; [`mise.toml`](../../../mise.toml) |
| 0 egress hors plateforme | **Non mesuré.** Aucun document ne définit la frontière pour la 13b. Deux documents en donnent une lecture, non tranchée : docs/01 (ligne 103, « Offline » : « Toutes les entrées viennent de Zot ou des snapshots internes ») et le schéma de docs/02 (lignes 48 et 74 : ORT dans la « Zone Analyse », alimenté par Zot). La 13a tourne sans réseau sur banc : modules Go servis depuis la fermeture Hermeto en `GOPROXY`, Syft sur le cache local. Le doc 00 note que l'analyzer d'ORT « lance les gestionnaires de paquets (réseau) », et que ScanCode est « offline ». La méthode de mesure n'est pas fixée : banc sous `unshare --net` sur l'hôte, ou flux observés dans le cluster | [README de la 13a](../13a-licences/README.md), lignes 7 et 8 ; [doc 00](../../../docs/00-etude-existant.md), lignes 293 et 294 ; [docs/01](../../../docs/01-exigences.md), ligne 103 ; [docs/02](../../../docs/02-architecture.md), lignes 48 et 74 |
| Précision et rappel ≥ 95 % | **Aucune mesure.** Le seuil de la 13a (0 `NOASSERTION`, 100 % d'expressions SPDX valides, 0 erreur) ne mesure ni précision ni rappel. L'unité (composant, fichier, expression), le corpus et la vérité de référence ne sont écrits nulle part. *Additif du 03/12/2026 : corpus choisi (point 2, 18:44:14Z), vérité de référence validée par le propriétaire (point 1) ; unité ouverte* | README racine, ligne 132 ; [README de la 13a](../13a-licences/README.md), ligne 3 |
| Avec un référent juridique | *Additif du 03/12/2026 : le propriétaire tient le rôle (« Moi », 18:39:24Z, point 1).* **Aucun référent nommé dans le dépôt.** Le mot n'apparaît qu'au seuil et dans la 13a (lignes 48 et 63, et C5, ligne 220), toujours comme un avis attendu | README racine, ligne 132 ; [README de la 13a](../13a-licences/README.md) |

## Santé des outils (doc 04, lu, relevé du 28/10/2026)

| Outil | Verdict | Lu au doc 04 et au doc 00 |
|---|---|---|
| **ORT** (`oss-review-toolkit/ort`) | **« Sain »** (sans SECURITY.md) | Scorecard 6,3 (doc 04, ligne 90 ; verdict ligne 130). Doc 00, ligne 293 : pas de rpm ni de deb natif, « majeures cassantes chaque semaine », pas de SECURITY.md |
| **ScanCode toolkit** (`aboutcode-org/scancode-toolkit`) | **« À surveiller, hors chemin critique »** | Scorecard n/d (doc 04, ligne 91 ; verdict ligne 135). Doc 00, ligne 294 : lent ; stable de 01/2026, v33 en RC |
| ScanCode.io | « Sain » (ligne 130) | Alternative au doc 00 (ligne 295), avec DejaCode sous AGPL |
| ORT Server | « À surveiller, hors chemin critique » (ligne 135) | — |
| FOSSology, SW360 | FOSSology « À surveiller, hors chemin critique » (ligne 135), SW360 « Sain » (ligne 130) | Alternatives au doc 00 (ligne 296) |
| ClearlyDefined | Absent des verdicts lus | Écarté au doc 00 (ligne 300) : « Pas de dump offline » |

*Lecture de la session* : si ScanCode entre dans la porte ou dans une tâche dont dépend une release, il passe sur le chemin critique. **Ce serait un changement de verdict, donc une décision du propriétaire**, avec un plan de sortie. Le relevé date du 28/10. Le doc 04 demande de le régénérer chaque trimestre.

## Ce que d'autres documents renvoient à la 13b (listé, non adopté)

- **ADR 0005**, reporté à la 13b le 02/12/2026 ([index des ADR](../../../docs/adr/README.md), ligne 10) : les listes `allow`, `warn`, `deny` et `sourceObligation` de la politique ([`policy.json`](../13a-licences/policy.json), lignes 5 à 8) viennent du banc du 28/10. Elles n'ont jamais été validées, sauf `BSD-1-Clause` et `SunPro`. ORT, ScanCode et les curations ne sont pas mesurés. Dependency-Track est reporté en fin de projet.
- **13a**, [README](../13a-licences/README.md) :
  - ligne 47 : les 4 avertissements d'oras v1.3.6. Trois viennent de fichiers de licence que Syft ne reconnaît pas, et « c'est le rôle de ScanCode » de les trancher ;
  - ligne 48 et point C5 (ligne 220) : `opencontainers/go-digest` sous `Apache-2.0 AND CC-BY-SA-4.0`, embarqué par oras dans l'image de plateforme `outils-horodatage@c7bebae2`. Décision « Reporter à la 13b », avis juridique attendu ;
  - ligne 49 : curations versionnées dans un dépôt `ort-config`. **Aucun fichier de ce nom sur cette branche** (`git ls-files`) ; un dépôt Forgejo de ce nom n'est pas relu. `licences.py` lit les curations dans un fichier passé en option ;
  - ligne 63 : « ORT + ScanCode pour les licences « concluded » et la précision mesurée avec un référent juridique ».
- **13a, volet deb** ([prédictions](../13a-licences/resultats/paquets-predictions.md), lignes 60 et 85) : rien ne vérifie que les paragraphes DEP-5 du deb couvrent tous ses fichiers (licences conclues).
- **docs/01** ([exigences](../../../docs/01-exigences.md)) :
  - ligne 20 (B11) : « NOTICE et SBOM « concluded » attestés. Sources GPL conservées 10 ans », pour la 13a et la 13b ;
  - ligne 106 : « Politique ORT et DT, curations revues, obligations GPL ».
- **Doc 00, §14** ([licences](../../../docs/00-etude-existant.md), lignes 302 à 312) : métadonnées des distros (SPDX de Fedora, ancienne nomenclature d'EL9, DEP-5 non obligatoire) et obligations (sources GPL attachées et conservées 10 ans avec une offre écrite, règle LGPL des binaires Go statiques, alignement OpenChain ISO/IEC 5230 et 18974).

**Renvoyés ailleurs, pas à la 13b** : C1 et C4 au volet rpm ; C2 à la tâche signée. La tâche de confiance signée qui produirait `licences/v1`, et les licences dans Grafana, sont des réserves de la 13a sans brique désignée.

## Points qu'aucun document ne fixe

Ces points sont ouverts. Aucun n'est tranché ici, et la session n'y propose aucun seuil.

1. **Le référent juridique.** Qui il est, et ce qu'il valide. Sans lui, la clause « précision et rappel » ne peut pas être jugée. **Tranché le 03/12/2026 : « Moi »**, verbatim, réponse du propriétaire à 2026-12-03T18:39:24Z à la question « Qui tient le rôle de référent juridique pour la 13b ? Le seuil « précision et rappel ≥ 95 % » en dépend, et aucun référent n'est nommé dans le dépôt. » (choix proposés : moi, un tiers à nommer, personne pour le PoC, plus tard ; sans recommandation). L'option, telle qu'affichée : « Tu valides toi-même la vérité de référence (licences attendues) et les avis en attente, comme go-digest sous CC-BY-SA-4.0 (C5 de la 13a) ». Le propriétaire tient donc le rôle et valide la vérité de référence et les avis en attente. Restent ouverts l'unité et le corpus (point 2) ; « Moi » ne tranche pas C5 lui-même.
2. **Précision et rappel.** Unité de compte (composant, fichier, expression). Corpus (oras, sample-app, deb de la 07d, rpm de la 05, images d'outils de la plateforme). Vérité de référence, et qui l'établit. **Corpus tranché le 03/12/2026** : « oras v1.3.6, sample-app, deb 1.0.0-4 (07d), Images d'outils », verbatim (les quatre options cochées), réponse du propriétaire à 2026-12-03T18:44:14Z à la question « Sur quel corpus mesure-t-on précision et rappel pour la 13b (point 2) ? » (choix multiple, sans recommandation). Comptes affichés dans la question, au composant comme la 13a : oras 23 composants (1 erreur admise à 95 %), sample-app 3, deb 1.0.0-4 : 6 paragraphes DEP-5, 1 dépendance compilée et la bibliothèque standard de Go (aucune erreur admise sous 20 unités), images d'outils non comptées. Le rpm de la 05 n'était pas proposé. **Restent ouverts** : l'unité de compte (la question comptait au composant sans la trancher), la liste des images d'outils, et la façon d'agréger des corpus d'unités différentes. La vérité de référence est validée par le propriétaire (point 1).

   **Lectures locales du 03/12 pour l'agrégation** (sans réseau, sans Zot ni VM) :
   - **sample-app et deb 1.0.0-4 se recouvrent** : `go.mod` de sample-app demande `github.com/go-chi/chi/v5` v5.2.3 et `package-lock.json` ne contient que `marked` 16.4.1 ; le copyright du deb a un paragraphe pour chacun, plus `Files *` (Apache-2.0) ([journal](../13a-licences/resultats/paquets-deb_amont4.log), lignes 10 à 12). Le troisième composant de sample-app au banc de la 13a n'est pas nommé dans son journal ;
   - **oras revient dans les images d'outils** : `outils-horodatage` embarque oras 1.3.6 (C5 de la 13a) ;
   - **images d'outils** : 6 dépôts `plateforme/` au catalogue anonyme de Zot du 01/12 ([relevé](../20-kpi/resultats/e1-releve-zot-6.log), lignes 75 à 80) : `builder-go-voie-d`, `outils-horodatage`, `outils-prefetch`, `outils-scan`, `porte`, `rattrapage`. Aucun SBOM de ces images n'est archivé dans git : unités **non comptées**. La porte reste hors de cette brique ; seule la licence de ce que son image embarque entrerait dans le corpus.

   *Lecture de la session* : la vérité de référence devra être écrite et commitée avant tout passage d'ORT ou de ScanCode sur le corpus, comme des prédictions. Sinon la mesure est circulaire.
3. **« Hors plateforme ».** Ce qui compte comme plateforme (Zot, fermeture Hermeto, cluster), et comment on mesure l'egress. docs/01 (ligne 103) et docs/02 (lignes 48 et 74) en donnent une lecture, pas une définition pour la 13b.
4. **Place d'ORT.** Il peut remplacer `licences.py`, l'alimenter, ou n'en reprendre qu'une partie (scanner, evaluator, reporter). L'analyzer d'ORT lance les gestionnaires de paquets, en réseau. Le schéma de docs/02 le place dans la zone d'analyse, alimenté par Zot, sans dire ce qu'il y lit.
5. **rpm et deb.** ORT ne les lit pas nativement. Il reste à dire si ScanCode doit lire leurs sources (licences conclues du deb, renvoi ci-dessus).
6. **ScanCode sur le chemin critique.** Ce serait un changement de verdict (voir la santé).
7. **ADR 0005.** Sa rédaction revient à la 13b. Dependency-Track en reste dehors (reporté en fin de projet).
8. **Restes de la 13a sans brique** : la tâche signée qui produirait `licences/v1`, et les licences dans Grafana. Les inclure ou non dans la 13b est une décision du propriétaire.

**La porte reste hors de cette brique.**

## Accords nommés que la suite demandera

Chaque étape fera l'objet d'une question à part :

- requêtes externes (relevés, lectures aux tags) ;
- téléchargement des releases d'ORT et de ScanCode, et de leurs dépendances ;
- toute installation (runtime Java pour ORT, ScanCode et ses données) ;
- pods et Jobs dans le cluster ;
- signature avec une clé du PoC ;
- écriture dans le vrai Zot ;
- mise en service.

## J1 : relevé à distance, en lecture seule (proposé au cadrage, fait le 03/12/2026)

Rien n'est installé ni exécuté depuis l'extérieur. Seuls des textes sont lus.

1. **Santé d'ORT et de ScanCode toolkit**, à rafraîchir (relevé du doc 04 au 28/10) : `tools/health/scorecard.sh` (`api.securityscorecards.dev`) et `gh api` (releases, dernier commit, SECURITY.md, signatures ou attestations de release). Pour ScanCode, le Scorecard est n/d par l'API (doc 00, ligne 378 : il faut le CLI et un jeton) ; la santé se lit alors par `gh api`, comme pour ko à la 11.
2. **Forme de distribution**, par `gh api` (métadonnées des releases et contenu de fichiers aux tags) : fichiers publiés, sommes et signatures, runtime demandé (version de Java pour ORT, de Python pour ScanCode).
3. **Fonctionnement hors réseau**, lu dans la documentation aux tags : ce que l'analyzer, le scanner et l'evaluator d'ORT appellent sur le réseau, et ce que ScanCode embarque.

Hôtes : `api.securityscorecards.dev` et `api.github.com`. Les points 1 à 8 restent ouverts. Ils se tranchent après J1, avec le propriétaire.

### Passage de J1 (« Lance J1 (Recommandé) », réponse du propriétaire à 2026-12-03T18:15:16Z)

Script [`j1-releve.sh`](j1-releve.sh), commité avant le passage (`06e43b42`). `gh` a servi ses identifiants enregistrés : « sans jeton », dans la question posée, était inexact. Passage de 18:16:13Z à 18:16:47Z, plus un complément (`ortref`, 18:17:09Z) sur le même hôte et le même objet, ajouté après coup : c'est un écart, annoncé dans les [prédictions et résultats](resultats/j1-predictions.md).

- **ORT** : 100.0.0 du 03/12, 65 releases en un an ; Scorecard 6,3 ; SECURITY.md absent des trois chemins lus ; archives signées en `.asc` (clé non lue), sans fichier de sommes ; JDK de construction 25 ; l'analyzer interroge les gestionnaires de paquets ; le scanner télécharge les sources des dépendances ; ClearlyDefined et `OrtConfig` figurent dans la configuration de référence, sans qu'un usage par défaut soit établi.
- **ScanCode toolkit** : **v33.0.0 du 01/12** (la prédiction P6, release stable de plus de 6 mois, est fausse) ; Scorecard « n/d » ; SECURITY.md absent des trois chemins lus ; aucun fichier de sommes ni signature sur 25 pièces ; stable précédente v32.5.0 du 15/01, préversion du 19/05 ; Python ≥ 3.10 ; 7 comptes humains en 90 jours, un compte fusionne 78 des 100 dernières PR.
- Prédictions : 5 tenues (P1, P2, P3, P5, P8 pour la construction), 2 fausses (P4, P6), 2 en partie (P7, P9).

J1 ne ferme aucun des points 1 à 8. *Lecture de la session* : les verdicts du doc 04 tiennent tels quels ; un additif daté y note le relevé, sans changer de verdict.

## Décisions

| Heure (UTC) | Réponse, verbatim | Question | Effet |
|---|---|---|---|
| 2026-12-03T17:48:42Z | « 13b (ORT + ScanCode) » | Quelle brique de 2c ouvre-t-on, en cadrage à sec seulement ? | Ouverture à sec |
| 2026-12-03T18:15:16Z | « Lance J1 (Recommandé) » | Je lance J1 de la 13b, le relevé à distance en lecture seule […] ? | J1 fait |
| 2026-12-03T18:39:24Z | « Moi » | Qui tient le rôle de référent juridique pour la 13b ? […] | Point 1 tranché : le propriétaire est le référent |
| 2026-12-03T18:44:14Z | « oras v1.3.6, sample-app, deb 1.0.0-4 (07d), Images d'outils » | Sur quel corpus mesure-t-on précision et rappel pour la 13b (point 2) ? […] | Corpus du point 2 tranché ; unité, liste des images et agrégation ouvertes |
| 2026-12-03T19:37:16Z | « on verra pour les licences plus tard, ce n'est pas la priorité » | Quelle unité compte-t-on pour précision et rappel dans la 13b (point 2) ? […] | Brique mise en attente ; unité non tranchée |
