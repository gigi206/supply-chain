# Rejeu de zéro « go-amont » : protocole du bloc 07d, squelette à sec (2026-12-01T07:50:18Z)

Option (b), choisie par le propriétaire le 2026-12-01T07:36:09Z ; fermeture et frontière dans l'[état des lieux](rejeu-go-amont-etat.md)
(additif de 07:49:18Z). **Squelette** : les étapes, leurs entrées et ce qui reste à relire. Aucun code n'est encore écrit ; chaque
étape aura ses prédictions avant tout lancement. Rien n'est lancé avant le relevé du scan planifié du 01/12 à 11:15Z.

Forme retenue : un **script frère** de `rejeu.sh`, appelé par lui à la place des étapes S4c à S6b de la 06, sur le modèle de
`05-rpm-mock/m5b-rejeu.sh` et `m5b-republier.sh` :
- une étape par appel ;
- un journal par étape, sous un libellé neuf à chaque tentative ;
- arrêt au premier digest différent de l'attendu.

Les scripts de mesure de la 07d ne sont pas appelés. Leurs constantes servent d'attendus.

Nom provisoire : `07d-deb-go126/rejeu-bloc.sh`.

## Avant le démontage

| N° | Étape | Contenu | À relire ou mesurer avant d'écrire |
|---|---|---|---|
| G1 | `garder` | Copier hors de `$W` ce que le bloc lit et que le rejeu ne produit pas. Empreintes épinglées, refus si une entrée manque ou diffère (modèle : `rejeu-entrees.sh garder`). | Liste exacte : ce qui, sous `$W/s4a-06`, `s4b-06` et `s4d-06`, est encore lu une fois les gardes des scripts de mesure écartées (gabarits rendus ? listes ?) ; archive Go et `.asc` (hors `$W`, à épingler seulement) |
| G2 | contrôle | Toutes les entrées de la 07d hors de git présentes et conformes. Refus avant tout démontage. | Branchement dans `rejeu.sh`, juste après `rejeu-entrees.sh garder` (l. 121-123) |

## Dans le rejeu, à la place des l. 234-266 de `rejeu.sh` (sous RKE2 et Cilium)

| N° | Étape | Produit attendu | Origine et points ouverts |
|---|---|---|---|
| B1 | 06 S1 amorce (gardée) | `amont/library/debian@7378260c` | inchangée |
| B2 | 06 entrées de l'hôte, `replacer` (gardée) | fichiers de S1 sous `$W` | inchangée ; la copie du deb de S3 devient inutile, mais sans effet |
| B3 | Variante de S4b, sources seulement | `builds/fermetures/sample-app-sources@50dc73f7` | `s4b.sh prealables` lit l'artefact de S4c (l. 41, 106), utile seulement à la fermeture deb : variante à écrire. La pipeline des sources est re-signée à chaque passage (signature non versionnée) : accord donné au lancement, comme aujourd'hui |
| B4 | Archive Go | `entrees/builders/go@2dfbca42` | logique de `entree-go.sh publier` (sans contrôle d'accord dans son code) ; archive dans `~/.cache/supply-chain-poc/10/telechargements` |
| B5 | Republication sans signature | tâches `4dac0609`, `588617b8` (06), `ee7e49ac`, `b4635986`, `fc29f221` (07d) ; pipelines `builder-sbuild:07d`, `prefetch-deb-sample-app:07d`, `sample-app-deb:07d-4` (`8ca3739a`) | fichiers signés dans git ; ordre imposé par les références ; même digest attendu qu'en service (à remesurer, comme RE1 à RE7 de M5b) |
| B6 | Réseau des PipelineRuns | règles de `pipeline-go.sh reseau`, `s4a.sh reseau`, `s4d.sh reseau` | à relire : lesquelles restent utiles sans S4a ni S4d |
| B7 | PipelineRun du builder | `builds/builders/sbuild-debian13@627a3614` | E6 de `pipeline-go.sh` ; `prefetch-deb` lit snapshot.debian.org dans le cluster |
| B8 | PipelineRun de fermeture | `builds/fermetures/sample-app-deb@e47f8719` | `fermeture-go.sh pipeline` ; mesuré identique en R4 |
| B9 | Artefact de packaging | `entrees/sample-app/packaging-deb@d4b7f14c` | depuis `poc/packaging` après la bascule ; R2 : « même digest quel que soit l'emplacement », à remesurer sur `poc/packaging` |
| B10 | PipelineRun du deb | `builds/sample-app-deb@17cc214b` | `construction-go-4.sh pipeline` ; ×2 identique en R6a |
| B11 | Déclencheurs | TriggerTemplate et CronJob de rattrapage sur la pipeline `8ca3739a` | à relire : `s4d3.sh deployer` (l. 226-229) et `declencheurs-go-4.sh gabarit` |
| B12 | Scan | CronJob `scan-sample-app-deb` sur `17cc214b`, fraîcheur, `entrees-scan pose`, Grafana | `s6a.sh periodique`, `fraicheur` et `grafana` portent sur `60f25f5c` : variantes ; attente hors de 09:00-12:59 UTC gardée |
| B13 | VSA (avec `POUSSER_VSA=1`) | VSA `5bca79d7` re-poussée, relue | bundle `e9-vsa.bundle.json` ; modèle `s6b.sh pousser_vsa` et `lire_vsa` |
| B14 | Porte | deb `17cc214b` admis | variante de `porte-go-9.sh` sans `60f25f5c` ; liste revue sans `746c2e11` ni `3726ff0b` |

## Dans le dépôt, avant le rejeu

| N° | Contenu | Point ouvert |
|---|---|---|
| D1 | Bascule de `poc/packaging` sur la variante 1.0.0-4 de la 07d | P2 de `deb-go-4.sh` cassé ensuite : réserve écrite, script de mesure figé ; `lintian.sh` de la 06 hors rejeu |
| D2 | `taches.yml` : retrait de `746c2e11` et `3726ff0b`, commentaire de la l. 110 | rendu de la ConfigMap `porte` changé : il n'est posé que par le rejeu (J6), pas sur le cluster en service |
| D3 | `g7-etat.sh` (l. 32) sur `17cc214b` | sans appelant ni timer : correction en place |
| D4 | En-têtes de `rejeu.sh` : additif daté pour le bloc 07d | contradictions de la doc touchées par le chantier seulement |

## Après le rejeu (accords nommés)

- Clés publiques relues et commitées, `releve-dates.py ecrire`, pose des KPI (procédure de la 20).
- VEX re-signés : liste à recompter à sec.
- `releve-zot.sh` réécrit (VSA et VEX de `60f25f5c` absents, `734e2abd` absent).
- La 09 : intégrée au rejeu ou refaite à la main, au choix du propriétaire, à poser à cette étape.

## Ordre de travail à sec

1. G1 et B3 (lectures de `$W` et variante de S4b), puis B5 (banc de republication dans un Zot jetable, comme M5b) ;
2. B4, B6 à B11 ;
3. B12 à B14, D1 à D4 ;
4. Prédictions du rejeu entier ; accord de lancement, avec `TAG_05` et libellé neufs, et `POUSSER_VSA=1` nommé à part.

## Additif (note de 2026-12-01T08:08:55Z) : G1, G2, B2 et B3 mesurés à sec

Lectures seules (code et journaux), sur avis du conseiller. Rien n'est lancé.

**Ce que le démontage efface.** `vm.sh detruire` (l. 152-155) n'efface sur l'hôte que `$W`, le kubeconfig du PoC et les volumes
des VM. Les caches de la 07d (`~/.cache/supply-chain-poc/07d/…`), `10/telechargements`, `03/f2/f-1` et `08/secrets` survivent.

**G1.** Les phases `pipeline` de `pipeline-go.sh`, `fermeture-go.sh` et `construction-go-4.sh` ne lisent rien sous `$W`. Elles
prennent une référence de bundle, un podTemplate et, pour le deb, `COMMIT` et `DEPOT_GIT`. Toutes les lectures de `s4a-06`,
`s4b-06` et `s4d-06` par la 07d sont des témoins de la 06, dans les étapes `prealables` : elles sont écartées.
- Le rejeu reproduit déjà le commit `6391fd43` (`rejeu-un-trait-1.log`, l. 486) et la fermeture des sources `50dc73f7`
  (`rejeu-06-reprise-a.log`, l. 438, deux exécutions).
- **Rien à copier pour B3 à B10.** Pour B11 à B14, relevé par grep (`rejeu-entrees.sh`, `s4d3.sh`, `s6a.sh`, `s6b.sh`,
  `entrees-scan.sh`, `.py` et `rejeu/` de la 07d) :
  - `s4d3.sh` (l. 43-44) lit `$W/s4d-06/pipeline.ref` et refuse s'il manque : B11 devra fournir `8ca3739a` ou passer par une
    variante, à trancher à l'écriture de B11 ;
  - `s6a.sh` (l. 44) et `s6b.sh` (l. 102) lisent le deb de S3 sous `$W`, mais seulement dans `etape_releve`, hors rejeu ;
  - `s6b.sh` (l. 412) lit la comparaison de S4a dans `etape_chroot`, hors rejeu ;
  - aucune autre lecture sous `$W` ; le contenu des variantes de B12 à B14 reste à relire.
- **Contrainte du script frère** : il ne lit rien sous `~/.cache/supply-chain-poc/07d/` (`pipeline.ref`, `bundle-predit`,
  `fermeture-predite`…). Ses attendus sont des constantes tirées de git. Sinon ces caches deviendraient des entrées à épingler.
- **Entrées de l'hôte hors de `$W`**, mesurées le 2026-12-01T08:05:18Z :

  | Fichier | sha256 | Octets | Concordance |
  |---|---|---|---|
  | `10/telechargements/go1.26.11.linux-amd64.tar.gz` | `9849f4e0…` | 66999944 | `GO_SHA` de `entree-go.sh` |
  | `07d/asc/go1.26.11.linux-amd64.tar.gz.asc` | `4ac6cc78…` | 833 | `asc-emetteur.log` |
  | `07d/asc-cle/google.gpg` | `9e479e8c…` | 14946 | empreinte de clé `EB4C1BFD…` (`asc-cle.log`, l. 12) ; sha256 du fichier jamais archivé avant |

  `entree-go.sh publier` ne lit que l'archive : épingler le `.asc` et la clé reste facultatif.
- **G1 n'a donc rien à garder : il devient un contrôle et fusionne avec G2.**

**G2**, sur le modèle de `rejeu_entree` de `05-rpm-mock/m5b-rejeu.sh` (l. 111 et suivantes), avant tout démontage :
- journaux et dossiers du libellé absents ;
- client `tkn`, fuseau, `SOURCE_DATE_EPOCH` absente ;
- `test -s` de `taches.key` ;
- sha256 de l'archive Go ;
- `tkn … verify` des 8 fichiers signés de la fermeture contre `taches.pub`.

**B2.** Les entrées remises par `replacer` (InRelease et Packages.xz de S1, deb de S3) ne sont lues que par S4a, S4c et S4d
(grep), et par les `releve` de S6a et S6b, hors rejeu. Sans S4a, S4c ni S4d, B2 n'a plus de lecteur. La garder est sans effet, et
`garder` contrôle toujours ces empreintes. La retirer allège le rejeu. À décider à l'écriture du script frère.

**B3 : il n'y a pas de variante à écrire.** Le texte « variante à écrire » du tableau est corrigé par cet additif.
- Le couplage à S4c se limite à quatre étapes de `s4b.sh` :
  - `prealables` : l. 106, packaging tiré du layout de S4c, puis `liste`, qui exige 162 lignes et un verrou égal à
    `poc/packaging` ;
  - `taches_deb` : `liste` ;
  - `deb` : la fermeture à 162 paquets, remplacée par B8 ;
  - `comparaison` : elle lit `deb-1.digest` en premier.
- `taches_sources` et `sources` sont autonomes :
  - `remplacer` ne reçoit pas `LISTE` ;
  - `ref_revue` lit `taches.yml` (`publier-fermeture` `7fa92ad3`, que D2 garde) ;
  - `bundle` (commun.sh) lit `$T/auth/docker`, écrit par `taches_sources` ;
  - `executer` lit `$T/prefetch-sources-sample-app.ref`, écrit par `signer_pipeline`.
- **B3 = `s4b.sh taches_sources sources` tel quel**, plus, dans le script frère, un contrôle de `$W/s4b-06/sources-1.digest`
  égal à `sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21`. Aujourd'hui `executer` ne compare que
  les deux passages entre eux. Ni copie ni option dans `s4b.sh`, qui reste appelé par le rejeu actuel.
- Ce qui est perdu, couvert par l'épingle du digest :
  - la moitié « sources » de `comparaison` (fichiers gomod égaux à F2, integrity npm) ;
  - les essais de `prealables` (contrôle npm de la v2, faux miroir de `publier-fermeture`).
- Rappel : `taches_sources` re-signe la pipeline des sources à chaque passage (signature non versionnée). L'accord est donné au
  lancement, comme aujourd'hui.

Suite de l'ordre de travail : B5, banc de republication dans un Zot jetable, comme M5b.

## Additif (note de 2026-12-01T08:25:05Z) : B5 mesuré à sec

Banc [rejeu-go-amont-b5-banc.sh](rejeu-go-amont-b5-banc.sh) dans un Zot jetable 2.1.22 sur loopback, prédictions et résultat dans
[rejeu-go-amont-b5-predictions.md](rejeu-go-amont-b5-predictions.md) : 91 OK, 1 KO, qui vient du contrôle (C3, forme `$REG/…` de
`construction-go-4.sh` l. 67) et non de la mesure.

- Les 8 fichiers signés de git redonnent les digests en service, sous `TZ` absente (fuseau de l'hôte, `Europe/Paris`) comme
  sous `TZ=Europe/Paris`, et en diffèrent tous sous UTC. Le script frère fixe donc `TZ=Europe/Paris` et retire
  `SOURCE_DATE_EPOCH`, comme `m5b-republier.sh`. `commun.sh` et `rejeu.sh` ne fixent pas `TZ` : ils dépendent du fuseau de
  l'hôte.
- Attendus des pipelines, à épingler avec leur source : `271dbb2f…` (`pipeline-go-bundle.log` l. 10), `83169ee0…`
  (`fermeture-go-bundle.log` l. 5), `8ca3739a…` (`construction-go-4.sh` l. 67, `construction-go-4-bundle_pipeline.log` l. 8).
  Les tâches ont leur référence exacte dans `taches.yml`.
- B5 n'est pas une étape unique si le contrôle « références présentes dans Zot » est gardé :
  - B5a : tâches `4dac0609`, `588617b8`, `ee7e49ac`, `b4635986`, puis la pipeline `83169ee0`, après B1 ;
  - B5b : pipeline `271dbb2f`, après B4 ;
  - B5c : tâche `fc29f221`, après B7 ;
  - B5d : pipeline `8ca3739a`, après B3, B8, B9 et B5c.
- Non couvert : TLS, authentification et compte `poc-ecriture` du vrai Zot, admission par Trusted Resources, Kyverno.

Suite de l'ordre de travail : B4, puis B6 à B11.

Note de 2026-12-01T08:26:44Z, sur avis du conseiller :
- Critère littéral des prédictions (92 OK) non atteint : 91 sur 92. Le verdict « tenue » repose sur H, P et U ; C3 a été relu
  hors journal.
- Les attendus sont les valeurs consignées dans git (liste revue, journaux de poussée), pas une lecture du vrai Zot.
- Prérequis de plateforme de B5a à B5d, situés dans `rejeu.sh` avant la l. 234 (origines : état des lieux) :
  - `c7bebae2` : J5 (l. 131) ;
  - `68e0ae70` et `7fa92ad3` : F2 de la 03 (l. 150) ;
  - `d21931f3` : J7 construction (l. 151).
- Point ouvert pour B7 à B10 : sous quels tags republier, et quelles étapes relisent une pipeline par tag plutôt que par
  digest. À trancher à l'écriture du script frère.

## Additif (note de 2026-12-01T08:51:43Z) : travaux Nix menés à côté, à prendre en compte avant le rejeu

Le propriétaire demande d'en tenir compte : ces travaux ne remplacent rien ici, mais ils éclaireront une décision future. Ils
sont sur la branche `claude/nix-flake-s3-cache-b7dd5c`, gardée à part : 183 commits depuis `fa1a24be`, tête `e1304e95`.
L'index des jalons B2 à B38 est `poc/benchmarks/nix/README.md` de cette branche. Relu dans git local, sans requête externe.

Ce qu'un rejeu de zéro lancé depuis cette branche-ci leur ferait :

- **Clés Nix d'OpenBao.** J3 recrée OpenBao, et `rejeu.sh` ne recrée ni le moteur `nix-transit/` ni ses deux clés
  ed25519, qui sont non exportables. Ces clés sont `supply-chain-nix-1` (narinfo du cache) et
  `supply-chain-attestation-1` (provenances). Leurs clés publiques changeraient, et tout le cache `cache-openbao` serait à
  re-signer : 3 598 narinfo et 18 G sur l'hôte, hors du cluster. La branche Nix l'écrit elle-même (b11.md l. 69, b12.md l. 44,
  b16.md l. 95). Aucun fichier de cette branche-ci ne nomme `nix-transit` (git grep : 0).
- **Loki et alertes.** `max_line_size: 960KB` (`19b-journalisation/config/loki.yaml`) et l'alerte LignesPerdues
  (`19-observabilite/config/regles/alertes.yml`, `alertes-tests.yml`) n'existent que dans la branche Nix. `rejeu.sh` pose
  les deux depuis git (19b L2 `installer`, 19 O3 `deployer`). Le rejeu remettrait donc la limite à 256KB, et les lignes
  d'audit de 406 000 octets d'une signature de provenance seraient refusées sans alerte.
- **Zot.** `nix/traefik@sha256:aaebc3ab…` (B38, sans étiquette) disparaîtrait avec sc-stockage.
- **Outils et contrôle.** `mise.toml` et `mise.lock` (versitygw 1.11.0) et `tools/secrets-depot.sh` (motifs des
  secrets Nix) n'existent que dans la branche Nix.
- **Constat de B38, non corrigé.** Sur sc-stockage, `sc-stockage.poc.test` se résout en 127.0.1.1, alors que Zot n'écoute
  que sur 192.168.161.13:5000. L'origine n'est pas trouvée dans `08-trust-plane`.

Une fusion à blanc (`git merge-tree`) sort à 0, sans conflit. Choix à poser au propriétaire avant tout lancement :
reporter les fichiers partagés, fusionner la branche, ou rejouer sans eux. Dans les trois cas, il faudra aussi décider du sort
des clés de `nix-transit/`. Rien n'est reporté ni fusionné.

## Additif (note de 2026-12-01T08:59:05Z) : B4 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b4-predictions.md) (`609f7a89`) : 28 OK sur 28. L'archive Go republiée par la logique de
`entree-go.sh` redonne `entrees/builders/go@2dfbca42…`, sous TZ absente, sous Europe/Paris et sous UTC. Elle ne lit que
`10/telechargements`, ni `.asc` ni clé. Dans le script frère, B4 est donc `local` puis `publier` enchaînés dans son propre
dossier, comparés à la constante `2dfbca42…`. Le compte d'écriture du vrai Zot (`auth_zot`) reste le seul point non mesuré.

Suite de l'ordre de travail : B6 (règles réseau des PipelineRuns), puis B7 à B11.

## Additif (note de 2026-12-01T09:19:47Z) : B6 mesuré à sec, par lecture

Lectures seules, sans banc : il n'y a rien à calculer hors du cluster. Le conseiller a relu la conclusion et demandé trois
vérifications, faites ci-dessous.

**Qui pose quoi.** La 07d ne pose aucune politique réseau. `pipeline-go.sh reseau` est en lecture seule, et aucun autre script
de la 07d ne contient `netpol`. Les tâches de la 07d sont couvertes par des politiques déjà en place :
- `builds-sans-internet` (NotIn `prefetch-gomod`, `prefetch-deb`, `prefetch-rpm`, `prefetch-racine-rpm`) et
  `prefetch-deb-sortie` sont posées par `08c/sortie-builds.sh rejeu` (`rejeu.sh`, l. 228), **avant** le bloc remplacé. La
  sortie de `prefetch-deb` vers snapshot.debian.org (B7, B8) est donc déjà là.
- `builder-sans-sortie` (`tekton.dev/task: construire-builder`) n'est posée que par `s4a.sh reseau` (l. 237).
- `construction-deb-sans-sortie` (`tekton.dev/task: construire-deb`) n'est posée que par `s4d.sh reseau` (l. 240).

Ces deux dernières sont dans le bloc que (b) remplace : sans B6, elles manqueraient.

**Vérifications du conseiller :**
1. **`s4a.sh` et `s4d.sh` hors fonctions** (relevé par awk) : il n'y a que des affectations, `. commun.sh`, `mkdir -p $W/s4a-06`
   (ou `s4d-06`), `trap` et `lancer`. Aucune lecture d'une entrée de S1, S3 ou S4c au chargement. `etape_reseau` ne fait
   que `kubectl apply` du fichier de git et des relectures. Les deux étapes tournent donc seules sur un `$W` neuf.
2. **Lecteurs en aval.**
   - `s4d3.sh prealables` (l. 201) exige `networkpolicy/construction-deb-sans-sortie` : B6 doit passer avant B11.
   - `05/s1.sh m3_reseau` (l. 273 de `rejeu.sh`, après le bloc) ne fait qu'afficher les noms des politiques de `builds` et
     ne contrôle que sa propre politique. Le décompte « trois NetworkPolicy, deux CiliumNetworkPolicy » est celui d'un banc
     (`s1-m3-2-banc.sh`), pas d'une étape du rejeu.
   - `m1b-pipeline.sh` et `m4a.sh` ne sont pas appelés par `rejeu.sh`.
   - `git grep` des deux noms hors `resultats/` : `s4a.sh`, `s4d.sh`, `s4d3.sh`, `s5.sh`, `builder-go.sh`,
     `pipeline-go.sh`. Aucun autre script du rejeu ne les lit.
3. **Noms des tâches signées** (yq sur les fichiers signés) :
   - `builder-sbuild.signee.yaml` : `prefetch-deb`, `preparer-builder`, `construire-builder`, `publier-image` ;
   - `sample-app-deb-4.signee.yaml` : `preparer-deb`, `construire-deb`, `publier-image`.

   La sélection de `construire-builder` par `builds-sans-internet` et `builder-sans-sortie` est **mesurée** en service pour la
   07d (`pipeline-go-reseau.log`). Pour `construire-deb` de la 07d, aucune mesure archivée de la sélection n'existe : c'est
   **lu, non mesuré**. Le libellé est le même que dans la 06, où `s4d.sh reseau` l'a mesuré.

**B6 = `s4a.sh reseau` puis `s4d.sh reseau`, tels quels.** Les journaux vont dans `$RJ`, comme aujourd'hui. B6 se place
après la 08c (l. 228), avant B7 pour la première et avant B10 et B11 pour la seconde, donc en tête du bloc.

**Contrôle en lecture du script frère, avant B7.** Il reprend les requêtes de `pipeline-go.sh reseau` (`selecteurs.jq`) dans
son propre dossier, sans appeler ce script : il écrit sous `07d/pipeline-go` et ajoute un journal numéroté dans
`07d/resultats` à chaque passage. Le contrôle est étendu à `construire-deb` et `prefetch-deb`. Il porte aussi les deux
préconditions de B7 : `coschedule=workspaces` et la VerificationPolicy `taches-plateforme` en `enforce`.

Suite de l'ordre de travail : B7 (PipelineRun du builder), puis B8 à B11.

## Additif (note de 2026-12-01T09:22:56Z) : B7 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b7-predictions.md) (`81483ea3`) : 22 OK sur 22. B7 reprend `pipeline-go.sh pipeline`
par extraction de texte, sans l'appeler :
- fonctions `pr_json`, `fin_pr`, `val`, `mesure`, `borne` et `etape_pipeline` ;
- `T` = dossier du script frère, où il écrit `pipeline.ref` et `builder-sbuild.bundle-predit` depuis la constante
  `271dbb2f` ;
- E12 retirée : `749d746c` est le builder de S4a, que (b) ne reconstruit plus.

Le PipelineRun rendu est identique à celui qui a publié `627a3614`. `publier-image` pousse par digest seulement, donc aucun
tag n'est en jeu pour l'image. Prérequis : B1, B4, B5a, B5b et B6. Le PipelineRun lui-même (Kata, snapshot.debian.org,
Chains) n'est pas mesurable à sec.

Suite de l'ordre de travail : B8 (PipelineRun de fermeture), puis B9 à B11.

## Additif (note de 2026-12-01T10:21:07Z) : B8 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b8-predictions.md) (`96bdcb66`) : 18 OK sur 18. B8 reprend `fermeture-go.sh pipeline`
par extraction de texte (`pr_json`, `fin_pr`, `attendu`, `mesure`, `etape_pipeline`), sans ligne retirée. `T` est le
dossier du script frère, avec `pipeline.ref` (`83169ee0`) et `fermeture-predite` (`e47f8719`) écrits depuis des
constantes. Les deux PipelineRuns rendus sont identiques à ceux qui ont publié `e47f8719`.

`publier-fermeture` pousse par digest seulement : aucun tag n'est en jeu. Trois fonctions portent le même nom que dans B7 avec
un autre texte, donc B7 et B8 tournent chacune dans son sous-shell. Prérequis : B1, B5a et la plateforme (`7fa92ad3`).

Suite de l'ordre de travail : B9 (artefact de packaging `d4b7f14c`), puis B10 et B11.

## Additif (note de 2026-12-01T10:30:27Z) : B9 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b9-predictions.md) (`74655781`) : 13 OK sur 13. Une copie de `poc/packaging` de HEAD,
basculée (`debian/` et `verrou-deb.txt` de la variante, rien d'autre), redonne `entrees/sample-app/packaging-deb@d4b7f14c`
par la commande de `s4c.sh` et `deb-go-4.sh`, sous tous les fuseaux. La même méthode sur HEAD redonne `f0ed7a71`.

D1 se réduit donc à cette copie : 1 fichier ajouté, 5 modifiés, et l'empaquetage rpm de la 05 intact. Aucun script ne lit
`packaging-deb` par tag : le tag de publication reste un choix de lisibilité. B9 ne référence rien et se place dès que Zot
est en service, après D1 et avant B10.

Suite de l'ordre de travail : B10 (PipelineRun du deb), puis B11.

## Additif (note de 2026-12-01T10:38:28Z) : B10 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b10-predictions.md) (`a8ab430e`) : 23 OK sur 23. B10 reprend
`construction-go-4.sh pipeline` par extraction de texte, sans ligne retirée. `pr_json` ne lit que des constantes :
`PIPEGO` (`8ca3739a`), `COMMIT` (`6391fd43`) et `DEPOT_GIT`. Les deux PipelineRuns rendus sont identiques à ceux qui ont
publié `17cc214b`, déjà obtenu quatre fois (essai, deux PipelineRuns, rattrapage).

Seule adaptation : `R` et `SUF` sur le dossier du script frère, car `etape_pipeline` copie le journal de `construire` dans
`$R`. B7, B8 et B10 tournent chacune dans son sous-shell. Prérequis : B3, B5a, B5c, B5d, B6, B7, B8, B9, et le commit
`6391fd43` dans le Forgejo du rejeu.

Suite de l'ordre de travail : B11 (déclencheurs sur `8ca3739a`, `pipeline.ref` de `s4d3.sh`), puis B12 à B14.

## Additif (note de 2026-12-01T10:55:37Z) : B11 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b11-predictions.md) (`17b05eb3`) : 12 OK, 1 KO, une erreur de prédiction sur le compte
d'occurrences : 11 et non 7, sur 7 lignes. `s4d3.sh` ne tourne pas tel quel sous (b) : il lit `$W/s4d-06/pipeline.ref`,
compare à `s4d-deb-1` et attend `60f25f5c`.

B11 = une variante produite par le script frère, avec trois substitutions :
- `PIPE_DEB` devient la constante `8ca3739a` ;
- `DEB_DIGEST` devient `17cc214b` ;
- `s4d-deb-1` devient `s6-07d-deb4-1`.

Le diff fait 9 lignes, et plus rien ne renvoie à S4d. La référence est justifiée par les mesures de la 07d :
`declencheurs-go-4-sec-2.log`, l. 30 et 37, où la spec produite par le gabarit est égale à celle de `s6-07d-deb4-1`.
`declencheurs-go-4.sh` n'est pas repris : il fait basculer un état existant. L'étape `porte` de `s4d3.sh` relève de B14.

Le point ouvert de B5 sur les tags est tranché pour B7 à B11. Toutes ces étapes lisent les pipelines par digest
(`pipeline.ref`, `PIPEGO`, `PIPE_DEB` constants), et les images et artefacts sont publiés par digest. Le tag de
republication de B5 n'est donc qu'un choix de lisibilité, à reprendre de la 07d (`07d`, `07d-4`).

Suite de l'ordre de travail : B12 à B14 (scan, VSA, porte), puis D1 à D4.

## Additif (note de 2026-12-01T10:57:40Z) : B12 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b12-predictions.md) (`d01504b2`) : 9 OK sur 9. B12 est une variante de `s6a.sh` par
une seule substitution, `DEB_REF` de `60f25f5c` à `17cc214b` (l. 54). Elle est jouée comme aujourd'hui, avec
`periodique` (attente hors de 09:00-12:59 UTC gardée), `fraicheur`, `entrees-scan.sh pose` et `grafana`.

Le drop-in de fraîcheur qu'elle rend est identique à celui que la 07d a installé en R8 (`6112b4af`). `scan-go-4.sh` n'est
pas repris, car il fait basculer un état existant. `APP_REF` (`f5e6bcb0`) est reconstruit par J7. L'étape `porte` de
`s6a.sh` relève de B14.

Suite de l'ordre de travail : B13 (VSA), B14 (porte), puis D1 à D4.

## Additif (note de 2026-12-01T10:59:29Z) : B13 mesuré à sec

[Banc et prédictions](rejeu-go-amont-b13-predictions.md) (`9c39d9e6`) : 9 OK sur 9. Le manifeste de la VSA, reconstruit par
les lignes de `rejeu-go-4.sh pousser_vsa` avec le bundle de git et le sujet `17cc214b`, est identique à l'octet près au
manifeste poussé le 30/11 (`5bca79d7`). Aucun champ ne dépend de la date. La VSA se re-pousse donc sans être refaite, si B10
redonne `17cc214b`.

`rejeu-go-4.sh` n'est pas appelable tel quel : son journal existe, et il écrit sous `07d/e9`. Le script frère extrait les
deux étapes et ne change que ce chemin et le journal. Ouvert pour B14 : une VSA datée du 30/11 est-elle admise par la porte
après le rejeu ?

Suite de l'ordre de travail : B14 (porte), puis D1 à D4. Le relevé du scan planifié passe en premier après 11:15Z.

## Additif (note de 2026-12-01T11:00:56Z) : B14 mesuré à sec ; bloc B1 à B14 complet à sec

[Banc et prédictions](rejeu-go-amont-b14-predictions.md) (`113606d0`) : 8 OK sur 8. B14 est une variante de
`porte-go-9.sh juger`, sans `DEB06` ni le témoin J3 sur `60f25f5c`, que (b) ne reconstruit plus. La porte ne juge pas la
date de la VSA (`vsa.sh`) : la VSA `5bca79d7` reste recevable après le rejeu.

Tout le bloc B1 à B14 est désormais mesuré à sec :
- B1 et B2 sont gardées ;
- B3 et B6 sont des étapes de la 06 appelées telles quelles ;
- B4 et B9 sont des poussées comparées à une constante ;
- B5 est une republication sous `TZ=Europe/Paris` ;
- B7, B8, B10 et B13 extraient du texte de la 07d, chacune dans son sous-shell ;
- B11, B12 et B14 sont des variantes par substitution ou par retrait de lignes, produites par le script frère.

Suite de l'ordre de travail : D1 à D4 (changements du dépôt), puis les prédictions du rejeu entier et l'accord de lancement.
Le relevé du scan planifié passe d'abord, après 11:15Z.

## Additif (note de 2026-12-01T11:01:54Z) : D1, lecteurs de poc/packaging relus à sec

Lecture seule ; rien n'est modifié dans le dépôt. B9 a établi que D1 copie `debian/` et `verrou-deb.txt` de la variante de la
07d dans `poc/packaging`. Cela fait 1 fichier ajouté et 5 modifiés. Les fichiers rpm, `sources.sh` et le README ne changent
pas. J'ai relu par `git grep` qui lit la partie deb de `poc/packaging` (`debian/`, `verrou-deb.txt`).

**Dans le rejeu sous (b) : aucun lecteur.**
- `06/s1.sh amorce` (B1) ne lit pas l'archive de packaging. Elle n'est lue que par `prealables`, `essais` et `relance`,
  hors rejeu.
- `s4b.sh` ne compare `verrou-deb.txt` qu'à la l. 82, dans `liste`, appelée par `prealables` et `taches_deb`, hors B3.
- La 05 ne lit que `sample-app.spec` et `verrou-rpm.json`, que D1 ne touche pas.
- `rejeu.sh` n'appelle pas `sources.sh`.

**Hors rejeu, ce que D1 change** (à consigner en réserve au moment de D1) :
- `deb-go-4.sh prealables`, P2 : la variante n'est plus « HEAD + correctif ». C'est connu (état des lieux), et le script de
  mesure est figé.
- `06/lintian.sh`, l. 253-256 : « debian/control de 1.0.0-2 égal à celui de HEAD » deviendrait un écart. C'est une mesure
  figée de la 06.
- `13a-licences/paquets.sh`, l. 103 : la comparaison au copyright de `poc/packaging` (`REF_CR` par défaut) viserait le
  copyright 1.0.0-4 (`d8a1747f`).
- `poc/packaging/sources.sh`, s'il est relancé : la révision et la date de l'orig et du paquet source Debian sont lues dans
  `debian/changelog` (l. 22 et 31), ce qui donnerait des fichiers 1.0.0-4. L'archive complète de la 05 est datée du commit
  (l. 33) et ne change pas.
- `06/s1.sh essais` et `relance` attendent les noms 1.0.0-2 dans l'archive de packaging, mais ne sont pas rejoués.

D1 est donc sans effet sur le rejeu lui-même. Ses effets touchent des scripts de mesure figés des briques closes, à lister en
réserve dans le commit de D1. Suite : D2 (liste revue), D3 (`g7-etat.sh`), D4 (en-têtes de `rejeu.sh`).

## Additif (note de 2026-12-01T11:54:02Z) : D3 et D4 faits, D2 tenue à sec

**D3, élargie à la l. 30.** La relecture de `g7-etat.sh` a montré que la l. 30 était périmée elle aussi : `IMAGE` (`3a7ca1b1`)
n'est plus la cible du CronJob `scan-sample-app` depuis la 07c (`f5e6bcb0`, `s6a.sh` l. 55). La v3 corrige donc les l. 30 et
32 (`f5e6bcb0` et `17cc214b`, digests repris des fichiers), et garde `DEB1` (`039949f9`) comme témoin du Zot du 20/11 : un 404
est attendu après un rejeu, et le script le lit sans échouer (`code` rend le code HTTP). Contrôles : syntaxe, shellcheck (les
deux avis existaient en v2), diff de 3 lignes changées et 3 lignes d'en-tête. Le script n'est pas lancé. Empreinte : v2
`a12f0653…`, v3 `6ee60bd0…`. Seule la tâche `supply-chain-g7-premiere-suppression`, désactivée depuis le 23/11 et jamais
lancée, attend la v2 : elle s'arrêterait à son étape 1. Elle n'est pas touchée.

**D4.** Un additif daté dans l'en-tête de `rejeu.sh` dit de ne pas lancer le rejeu en l'état. Le bloc 06 y reconstruit encore
`60f25f5c`, et le script frère du bloc 07d n'est pas encore écrit. Seuls des commentaires changent ; la syntaxe est valide.

**D2, tenue à sec** ([prédictions et résultat](rejeu-go-amont-d2-predictions.md), 12 OK). Le retrait de `746c2e11` et de
`3726ff0b` laisse les 39 tests de la porte et les trois tâches du deb `17cc214b`. Seules des étapes de mesure de la 07d,
hors rejeu, les lisent encore. **Non appliquée** : c'est un changement de politique, soumis au propriétaire.

**D1 reste à appliquer.** Elle n'a été que relue (additif de 11:01:54Z). B9 attend `d4b7f14c` depuis `poc/packaging` « après
la bascule », et l'ordre place D1 avant B10. D1 vient donc avant les prédictions du rejeu entier.

## Additif (note de 2026-12-01T11:55:23Z) : D1 appliquée

`poc/packaging/debian/` et `poc/packaging/verrou-deb.txt` sont remplacés par ceux de `07d-deb-go126/packaging`, tirés de HEAD
par `git archive`. Cela fait 1 fichier ajouté (`debian/sample-app.lintian-overrides`) et 5 modifiés. Les blobs et les modes
indexés sont identiques à ceux de la variante : B9 a mesuré `d4b7f14c` sur exactement ces octets. Les fichiers rpm, `sources.sh`
et le README avant sa note ne changent pas. Une note datée du README de `poc/packaging` dit ce qui ne vaut plus pour le deb
(`golang-go` 1.24, licences) et liste en réserve les effets hors rejeu relus à 11:01:54Z.

État du bloc D : D1, D3 et D4 faits ; D2 tenue à sec, en attente de l'accord du propriétaire. Suite : prédictions du rejeu
entier, puis accord de lancement.

## Additif (note de 2026-12-01T11:58:16Z) : conséquence de D1 sur `rejeu.sh` tel quel, relue sur avis du conseiller

L'additif de 11:54:02Z disait D1 « sans effet sur le rejeu » : cela ne vaut que sous (b). `rejeu.sh` tel qu'il est lit
`poc/packaging` dans son bloc 06. « 06 (S4c) » (C2, `s4c.sh` l. 83) et « 06 (S4b) » (`liste`, `s4b.sh` l. 82) comparent à
`verrou-deb.txt` des verrous de la 1.0.0-2. Lu, non mesuré : le rejeu s'arrêterait en échec, fermé, au plus tard à « 06 (S4b) ». La
phrase de l'additif D4 de `rejeu.sh` (« reconstruit encore le deb 1.0.0-2 ») est corrigée par une suite datée, et la réserve est
ajoutée au README de `poc/packaging`. `docs/03` (ligne 07d) et le README de la 07d sont mis à jour. Aucun ADR ne change
(`0007` dit seulement que le packaging vit dans `poc/packaging`).

## Additif (note de 2026-12-01T12:00:49Z) : D2 appliquée

Sur l'accord du propriétaire « Oui, applique D2 » (12:00:08Z), `taches.yml` perd `construire-builder@746c2e11` et
`construire-deb@3726ff0b`. C'est la fin de « Garde les deux » (26/11) pour `746c2e11`. Hors commentaires, le fichier est égal à la
variante du banc D2 (12 OK). Réserves, relues à sec :
- `pipeline-go.sh prealables` et `construction-go-4.sh prealables` (`listee` sur `CB06`, `CD06`) et `porte-go-9.sh poser` (l. 59)
  échoueraient si on les relançait ; ce sont des scripts de mesure figés de la 07d ;
- `porte_test.rego` garde `3726ff0b` comme constante de test ; les 39 tests passent avec la liste réduite ;
- la ConfigMap `porte` en service n'est pas touchée. Dès qu'elle sera reposée (J6 au rejeu), `60f25f5c` serait refusé s'il était
  rejugé.

Bloc D terminé : D1, D2, D3 et D4 faits. Suite : prédictions du rejeu entier, puis accord de lancement. Le choix sur les travaux
Nix (clés `nix-transit/`, Loki 960KB, alerte LignesPerdues) est à poser avant le lancement.

## Additif (note de 2026-12-01T12:45:36Z) : lectures avant l'écriture du script frère, sur avis du conseiller

Le conseiller a demandé quatre lectures avant d'écrire le script frère, et de n'écrire les prédictions du rejeu entier
qu'une fois le script écrit et son banc tenu : une prédiction sur un script absent n'est pas falsifiable. Lectures seules
(code et journaux), rien n'est lancé.

**1. Les 21 références de la liste revue.** Chacune a une étape productrice dans le rejeu sous (b) :
- `publier-essai` `17b50c7c` : J6 et 07c. `836cd080` reste listée sans être republiée : aucune étape ne l'exige dans Zot ;
- `construire-image` `66a9f298` et `4dcbc4b7`, `preparer-entrees` `2070d601`, `publier-image` `d21931f3` : J7 (construction) ;
- `prefetch-gomod` `5e7e5662` (version 1) et `publier-fermeture` `7fa92ad3` : F2 de la 03 ; `prefetch-gomod` `170bef53`
  (version 2, `s4b-taches_sources.log` l. 5) : B3 ;
- `prefetch-deb` `4dac0609`, `construire-builder` `ee7e49ac`, `preparer-builder` `b4635986`, `preparer-deb` `588617b8`,
  `construire-deb` `fc29f221` : B5a à B5c ;
- les sept références rpm (`9afe09db`, `b9bbeba3`, `2f65f390`, `d7f01398`, `ca03f189`, `16a32993`, `bdde08ed`) : bloc 05.

Aucun script n'en compte le nombre. Les lecteurs (`listee` de `commun.sh`, `liste_revue` de `s4a.sh`, `ref_revue` et
`LISTE_REVUE` de la 05 et de la 06, `politique.sh` l. 528, `preuves.sh` l. 1210) cherchent une référence précise, qui reste
listée.

**2. Le scan sans VEX.** Le rejeu recrée la clé `vex` et vide Zot : B12 et B14 tourneront sans VEX, comme R8. La règle de
la porte qui lit le VEX est `scan.kev_without_vex` (`07a/politique/porte/scan.rego`) : elle ne refuse que les KEV sans VEX
valide. Le scan sans VEX de `17cc214b` (`scan-go-4-cible.log`, l. 12) relève 5 vulnérabilités, 0 KEV. J2 de `juger` (scan
« ok ») reste donc atteignable sans VEX. C'est lu et mesuré le 30/11, mais non garanti au rejeu : une base Grype du jour qui
marquerait une de ces vulnérabilités KEV ferait refuser le deb jusqu'au VEX. `s6a.sh grafana` compare Grafana au journal
de `periodique`, sans compte de VEX en dur.

**3. Blocs 05 et 20.** Par `git grep` sur les scripts appelés par le rejeu, aucun ne lit `$W/s4a-06`, `s4c-06` ou `s4d-06`,
ni `749d746c`, `60f25f5c`, `f0ed7a71`, `3726ff0b` ou `746c2e11`. Une seule lecture de `$W/s4b-06` existe dans
`m1b-construction.sh` (l. 246, `entrees_hote`, qui lit `comparaison/sources`), mais seulement depuis `etape_local` :
`m5b-rejeu.sh construction_rpm` ne l'appelle pas. Il exige en revanche la fermeture `50dc73f7` dans Zot, que B3 publie.
`20-kpi/releve/dates-git.tsv` porte `749d746c`, `f0ed7a71` et `3726ff0b` comme pins ; `pose_rejeu` recalcule ce relevé
depuis l'arbre (après D1 et D2), ce qui le rend différent de HEAD : c'est prévu par la procédure de la 20.

**4. Ce que la 07d a posé hors de B1 à B14.**
- `porte-go-9.sh poser` (liste revue dans la ConfigMap `porte`) : J6 la pose depuis `taches.yml`, après D2.
- R7 et l'étape 7 (OpenPGP, `signes/**` par `poc-lien`, attestations de lien par la clé Transit `lien`) : c'est la 09. J3
  recrée OpenBao, donc la clé `lien` : refaire la 09 demande des signatures neuves. Elle est rangée dans « Après le rejeu »,
  au choix du propriétaire.
- R9 (VEX `5639b111`) : « VEX re-signés ».
- R10 et e16 (KPI) : « pose des KPI ».
- Drop-in de fraîcheur et `entrees-scan` : B12. Déclencheurs : B11. `g7-etat.sh` : D3, sans appelant.

**Forme du script frère, retenue avant l'écriture.**
- Un `TAG` obligatoire, neuf à chaque tentative, comme M5b. Sous RKE2 et Cilium, `rejeu.sh` refusera avant le démontage
  un rejeu sans `TAG_07D`, au lieu de sauter le bloc : sans lui, il n'y a plus de deb. C'est la leçon de l'incident m5b-1.
- Les scripts de la 07d sont **sourcés** dans le sous-shell de chaque étape, comme les scripts de M1b par `m5b-rejeu.sh`,
  sans argument : leur boucle d'appel ne fait rien, et `T`, `R` et `SUF` sont réaffectés au dossier et aux journaux du
  script frère. Les bancs B7, B8 et B10 ont rendu les PipelineRuns avec les fonctions de ces scripts. Le sourçage garde
  leurs constantes, au lieu de les recopier.
- Les variantes B11, B12 et B14 sont produites dans le dossier du script frère par les substitutions et retraits mesurés
  par les bancs. S'y ajoute la redirection des chemins : `h06` ou `h` en clair, journaux et `T` dans le dossier du TAG.
- L'étape `entree` (G2) ne touche que l'hôte : elle sera lancée réellement sous un TAG de banc.
- Le banc du script frère comparera à l'octet ses variantes et ses rendus à ceux des bancs tenus.

Suite : écriture du script frère, son banc, puis le branchement dans `rejeu.sh` et les prédictions du rejeu entier. Le choix
sur les travaux Nix conditionne les prédictions de « 19b (L2) » et « 19 (O3) » : il est posé avant leur commit.

## Additif (note de 2026-12-01T12:57:23Z) : script frère écrit et tenu à sec

`07d-deb-go126/rejeu-bloc.sh` est écrit (`1c9ff5ef`, mode 100755 depuis `b7cf3cbb`), et jamais lancé contre le cluster. Il
compte 19 étapes, dans l'ordre du rejeu :
- `entree` : G2, avant le démontage ;
- `sources` : B3 ;
- `reseau` : B6 ;
- `taches`, `go`, `pipeline_builder` : B5a, B4, B5b ;
- `builder`, `tache_deb`, `fermeture`, `packaging` : B7, B5c, B8, B9 ;
- `pipeline_deb`, `deb` : B5d, B10 ;
- `declencheurs` : B11 ;
- `scan_periodique`, `scan_fraicheur`, `scan_grafana` : B12 ;
- `pousser_vsa`, `lire_vsa`, `porte` : B13 et B14.

Le TAG est obligatoire. Les journaux vont sous `07d-deb-go126/resultats/rejeu-bloc-<TAG>/`, et le travail sous
`$W/rejeu-bloc-<TAG>`. Rien n'est lu sous `~/.cache/supply-chain-poc/07d/`.

Différences avec les bancs, toutes vérifiées par le banc du script frère :
- l'extraction de B10 ajoute `pipego_rempli`, qu'`etape_pipeline` appelle et que le banc B10 n'avait pas extraite ;
- `reseau` étend le contrôle à `preparer-deb`, `construire-deb` et `prefetch-deb`, et aux 8 dépôts signés ;
- les variantes et l'extraction de B13 redirigent les chemins vers le dossier et les journaux du TAG ;
- B4 et B9 ne poussent rien si l'objet est déjà présent avec le digest attendu (reprise).

[Banc et prédictions](rejeu-go-amont-bloc-predictions.md) :
- **Passage 1** : 23 OK, 2 KO, gardé tel quel. R2 était un défaut du banc. G1 était un défaut réel : le script n'avait pas le
  bit exécutable, et le rejeu se serait arrêté à `entree`.
- **Passage 2** : 25 OK, comme prédit. La sélection réseau calculée sur les 10 politiques versionnées de `builds` donne les
  triplets attendus. `entree` a tourné sous le TAG `banc-bloc-2`, et les 8 signatures sont acceptées.

**Constat en passant (lu, non mesuré).** Depuis le 24/11 (`617d8429`, 07c), `commun.sh` fige `RJ=${RESULTATS:-$R}` à son
chargement, avec `R` = `08-trust-plane/resultats`. `lancer` et `chrono` écrivent dans `RJ`. Les scripts de la 05 et de la 06 qui
réaffectent `R` après le chargement (`m5b-rejeu.sh`, `m5b-republier.sh`, `s4d3.sh`…) écriraient donc leurs journaux dans
`08-trust-plane/resultats` au prochain rejeu, et non plus dans leur brique. Les gardes « journal déjà présent » de M5b, qui
regardent `$R` de la 05, ne protégeraient plus rien. Les derniers journaux `m5b-rejeu-m5b-*` de la 05 datent du 23/11, d'avant
ce changement. Le script frère fixe `RESULTATS` et `RJ` lui-même. Pour le bloc 05, c'est à corriger avant le rejeu, ou à
prédire tel quel.

Suite : branchement dans `rejeu.sh` (bloc 06 remplacé, refus sans `TAG_07D` sous RKE2 et Cilium), puis prédictions du rejeu
entier.

## Additif (note de 2026-12-01T13:06:40Z) : script frère corrigé (passage 3), choix sur les travaux Nix préparé

**Script frère.** Le conseiller a relevé des défauts que le banc ne voyait pas, faute d'y jouer les poussées. Deux sont
confirmés par lecture et corrigés (`f918c53f`) :
- la pipeline `prefetch-deb-sample-app` cite `prefetch-deb@4dac0609`, du même groupe : B5a aurait échoué sur un Zot neuf.
  Elle a maintenant son étape, `pipeline_fermeture` ;
- le type de l'artefact de packaging était faux (`…packaging.v1` au lieu de `…packaging-deb.v1`).

`entree` exige aussi `ACCORD` et contrôle l'ordre des références. La VSA est comparée à git avant le push. Passage 3 du
[banc](rejeu-go-amont-bloc-predictions.md) : 30 OK, 1 KO de forme du banc (G2 : le témoin sans `ACCORD` est refusé comme
prédit, mais la ligne est tronquée en octets). Le script frère compte maintenant 20 étapes.

**Restent avant le branchement**, sur avis du conseiller :
- relire l'état posé par les étapes retirées (S4a, S4b deb, S4c, S4d) : tout `kubectl apply|create|patch|label`, tout `sudo`
  sur une VM, et l'auteur de `coschedule=workspaces` ;
- mesurer `RJ` sur l'hôte, puis chercher quelles étapes du rejeu relisent un journal de `lancer` sous `$R`. La correction
  passerait par `RESULTATS=` sur les appels de `rejeu.sh`, sans toucher `commun.sh`.

Au branchement : `entree` est appelée hors de `etape`, comme M5b, et le refus sans `TAG_07D` est éprouvé dans un banc, jamais
en exécutant `rejeu.sh`. La règle de reprise est écrite avec : TAG neuf, `scan_grafana` relit les journaux du même TAG, et
`deb` refuse des PipelineRuns existants.

**Choix sur les travaux Nix, préparé à sec** (lectures de git local, branche `claude/nix-flake-s3-cache-b7dd5c` à `e1304e95`) :
- **Les deux réglages en service se reportent seuls.** Il s'agit de `max_line_size: 960KB` dans `19b/config/loki.yaml`
  (`78c73c5a`), et de l'alerte `LignesPerdues` avec ses deux groupes de tests dans `19/config/regles/alertes.yml` et
  `alertes-tests.yml` (`69477cb9`). Depuis la base commune `fa1a24be`, HEAD n'a pas touché ces trois fichiers : le diff
  n'est fait que d'ajouts (4, 11 et 44 lignes). `rejeu.sh` les pose depuis git, par « 19b (L2) installer » et
  « 19 (O3) regles deployer », sans empreinte épinglée. Les étapes `ligne_longue` et `pertes_ligne` de `journalisation.sh`
  ne servent pas au rejeu.
- **Les tests de règles passent** sur ces mêmes contenus, mesurés par la session Nix (`19/resultats/b20-regles.log` de la
  branche) : promtool 3.13.5, « SUCCESS: 18 rules found », puis tous les tests en succès. « 19 (O3) regles » les rejoue
  dans la VM au rejeu.
- Sans report, le rejeu ferait régresser le service : retour à 256KB, et plus d'alerte sur les pertes.
- **Les clés `nix-transit/` ne sont pas un choix.** J3 recrée OpenBao : `supply-chain-nix-1` et
  `supply-chain-attestation-1` sont perdues dans tous les cas, et le cache `cache-openbao` serait à re-signer. Leur
  recréation revient à la session Nix.

Question posée au propriétaire : reporter les deux réglages, fusionner la branche, ou rejouer sans.

## Additif (note de 2026-12-01T13:25:02Z) : réglages Nix reportés

Choix du propriétaire, mot pour mot : « Reporter les 2 réglages » (2026-12-01T13:24:24Z), sur la question « Que fait-on des
réglages Nix en service avant le rejeu ? ». Les trois fichiers sont repris tels quels de `e1304e95` :
- `19b-journalisation/config/loki.yaml` : 4 lignes ajoutées ;
- `19-observabilite/config/regles/alertes.yml` : 11 lignes ajoutées ;
- `19-observabilite/config/regles/alertes-tests.yml` : 44 lignes ajoutées.

Les blobs sont identiques à ceux de la branche, et les trois fichiers YAML sont lisibles. Rien d'autre n'est repris de la
branche Nix, qui reste à part et n'est pas fusionnée. Rien n'est posé dans le cluster : les deux réglages y sont déjà en
service depuis B20.

Les prédictions du rejeu entier attendront donc, pour « 19b (L2) » et « 19 (O3) », la limite de 960KB, 18 règles et les tests
de `LignesPerdues`. Les clés de `nix-transit/` restent perdues par J3 : leur recréation revient à la session Nix.

## Additif (note de 2026-12-01T13:44:48Z) : état posé par S4a à S4d relu, `RJ` mesuré

Lectures du code (awk par fonction sur `s4a.sh`, `s4b.sh`, `s4c.sh` et `s4d.sh`) et une mesure sur l'hôte. Rien n'est lancé
contre le cluster, Zot ni les VM. Le conseiller était indisponible pendant cette tranche : rien n'est recommandé ici.

**Ce que posaient les étapes retirées.**
- **Cluster.** Deux `kubectl apply` seulement, tous deux dans `etape_reseau` : `builder-sans-sortie` (`s4a.sh` l. 223) et
  `construction-deb-sans-sortie` (`s4d.sh` l. 295). B6 les garde, par `s4a.sh reseau` et `s4d.sh reseau` tels quels. Le
  reste se limite aux `kubectl create` des PipelineRuns et aux pods d'essai, que leurs étapes suppriment.
- **VM.** Aucun `sudo`, `sur`, `ssh` ni appel de `vm.sh` dans les quatre scripts.
- **`coschedule=workspaces`.** Aucun script ne le pose. C'est la valeur par défaut de la ConfigMap `feature-flags` dans le
  `release.yaml` de Tekton v1.15.5 installé par J4 (sha256 `c2fe5c2a…`, relu par python). `politique.sh` (l. 400) ne
  fusionne que deux autres clés. La VerificationPolicy `taches-plateforme` vient de J6 (`politique.sh` l. 407).
- **Zot.**
  - Bundles signés poussés sous les tags `s4a`, `s4b` et `s4d`. Le bloc republie les 8 fichiers de la fermeture sous `07d`
    et `07d-4`.
  - Packaging de la 1.0.0-2 sous `entrees/sample-app/packaging-deb:s4c`, que B9 remplace par `d4b7f14c` sous `07d-4`.
  - Images `749d746c`, `60f25f5c` et `f0ed7a71`, que le rejeu sous (b) ne reconstruit plus.
- **Lecteurs de ces tags dans le rejeu** (`git grep` de `:s4[abcd]`) : aucun. Les seuls lecteurs du tag `s4c` sont
  `deb-go.sh` et `deb-go-4.sh` (U0 et U3, étapes de mesure de la 07d), et `s4b.sh prealables` (l. 41). Aucun des trois n'est
  dans le rejeu. Les images n'ont pas de lecteur (additif de 12:45:36Z, lecture 3).
- **Hôte.** `digest-attendu`, écrit par `s4d.sh prealables`, n'est lu que par `essai`, `pipeline` et `comparaison` de
  `s4d.sh`, toutes retirées. L'étape « 06 (S4d, prealables) » n'a donc plus de lecteur.

**`RJ` mesuré sur l'hôte** (2026-12-01T13:44:48Z). Pour chaque script, les lignes de chargement (`h05` ou `h06`, `here`, `. commun.sh`,
`R=`) sont exécutées dans un sous-shell neuf, d'abord sans `RESULTATS`, puis avec `RESULTATS=<brique>/resultats`. Le script
de mesure est hors du dépôt.

| Script | `R` | `RJ` sans `RESULTATS` | `RJ` avec `RESULTATS` |
|---|---|---|---|
| `05/m5b-rejeu.sh`, `05/m5b-republier.sh` | `05/resultats` | `08-trust-plane/resultats` | `05/resultats` |
| `06/s4a.sh`, `s4b.sh`, `s4c.sh`, `s4d.sh` | `06/resultats` | `08-trust-plane/resultats` | `06/resultats` |

Le constat de 12:57:23Z est donc mesuré. Sa cause est lue dans `617d8429` (24/11) : `R=${RESULTATS:-$here/resultats}` y
devient `R=$here/resultats` et `RJ=${RESULTATS:-$R}`. `lancer` et `chrono` écrivent depuis dans `RJ`, figé au chargement.
Les scripts qui réaffectent `R` après le chargement n'y changent plus rien. Le dernier rejeu (`0836894a`, un-trait-1) est
antérieur à ce changement : il écrivait encore dans la brique.

**Scripts du rejeu qui chargent `commun.sh`** (relevé dans le scratchpad) :
- `R` réaffecté après le chargement : `m5b-rejeu.sh`, `m5b-republier.sh`, `s4a.sh`, `s4b.sh`, `s4c.sh`, `s4d.sh` et `s4d3.sh` ;
- `08c/secrets.sh` réaffecte `R` à la même valeur et n'appelle pas `lancer` : sans effet ;
- les autres posent `here` sur leur propre brique (`06/s1.sh`, `05/s1.sh`, `08c`, `07a`, `20`, `kyverno-*`) : `RJ` est déjà
  leur dossier.

Après le branchement, restent appelés par `rejeu.sh` : `s4a.sh reseau`, `s4d.sh reseau`, `s4b.sh taches_sources sources`
(B3 et B6) et les 8 étapes de M5b. `s4c.sh`, `s4d3.sh` et les autres étapes de `s4a.sh` à `s4d.sh` sortent du rejeu. Le script
frère fixe lui-même `RESULTATS` pour ses variantes.

**Effets sans correction.**
- **Bloc 05.** Les journaux `m5b-rejeu-<TAG_05>-*.log` et `m5b-republier-<TAG_05>-*.log` iraient dans `08/resultats`. Or les
  trois gardes « journal déjà présent » regardent `$R` de la 05 : `rejeu_entree` (`m5b-rejeu.sh` l. 115-116),
  `construction_rpm` (l. 340) et `pipeline_construction` (`m5b-republier.sh` l. 140). Elles ne verraient rien. Le TAG neuf de
  chaque tentative évite seul l'écrasement.
- **B3 et B6.** `s4a-reseau.log`, `s4d-reseau.log`, `s4b-taches_sources.log` et `s4b-sources.log` iraient dans
  `08/resultats`, où ces noms sont absents. Aucune de ces quatre étapes ne relit un journal sous `$R`. Les seules lectures de
  `$R` dans `s4a.sh` (l. 116) et `s4d.sh` (l. 368, 441, 526, 558) sont dans des étapes retirées. Les mêmes noms existent dans
  `06/resultats`, réécrits à chaque rejeu jusqu'au 24/11 (`0836894a`, de 4 à 7 commits par fichier).
- `chrono.tsv` : les lignes de ces scripts vont dans `08/resultats/chrono.tsv`. C'est sans lecteur dans le rejeu.

**Correction.** Elle reste celle de 13:06:40Z : `RESULTATS=` sur les appels de `rejeu.sh`, sans toucher `commun.sh`. La mesure
le confirme : avec `RESULTATS=<brique>/resultats`, `RJ` revient à la brique.
- Pour la 05, la cible est `05/resultats`. Elle rend leur effet aux trois gardes, et les noms portent le TAG.
- Pour la 06, la cible reste à choisir avec le conseiller. `06/resultats` réécrirait quatre journaux commités, comme les
  rejeux d'avant le 24/11. Un sous-dossier propre au libellé du rejeu n'écraserait rien.

Suite : avis du conseiller sur la cible de la 06, puis branchement (bloc 06 remplacé, `RESULTATS=` sur B3, B6 et M5b, refus
sans `TAG_07D`), éprouvé dans un banc, puis prédictions du rejeu entier.

## Additif (note de 2026-12-01T14:01:29Z) : cible des journaux de la 06, branchement dans `rejeu.sh`, banc

**Avis du conseiller sur la cible de la 06.** Les journaux de B3 et B6 vont dans le dossier du TAG du script frère
(`07d-deb-go126/resultats/rejeu-bloc-<TAG_07D>`), créé par `entree` avant le démontage. La règle « journal jamais réécrit »
tranche :
- `06/resultats` réécrirait quatre journaux commités d'une brique close ;
- un dossier indexé par le libellé du rejeu serait réécrit par une reprise sous le même libellé ;
- les noms ne se heurtent pas (`s4b-taches_sources.log`, `s4b-sources.log`, `s4a-reseau.log` et `s4d-reseau.log`, contre
  `<étape>.log` pour le script frère), et `chrono.tsv` n'est qu'ajouté.

Les 9 appels de M5b, `entree` comprise, écrivent dans `05/resultats`.

**Mesure de `RJ` complétée**, à la demande du conseiller. Elle couvre tous les scripts que le rejeu appelle encore, y compris
ceux des tâches `mise` :
- `03/prefetch.sh` et `10/replay.sh` définissent leur propre `lancer` ;
- 01 (`forgejo.sh`, `executeur.sh`), 19, 19b, 08b, 08c, 07a (`plateforme.sh`), Kyverno et `06/s1.sh` chargent `commun.sh`
  avec `here` sur leur brique ;
- `s6a.sh`, `s6b.sh`, `rejeu-entrees.sh`, `entrees-scan.sh`, `vex-openbao.sh` et `kpi-pose.sh` ne chargent pas
  `commun.sh`.

Le défaut ne touche donc que M5b et `s4a.sh` à `s4d3.sh`. `fuites.sh` ne lit que les journaux des VM. B3 et B6 ne lisent rien
par `RJ` ; leurs lectures de `$R` sont dans des étapes retirées.

**Branchement** (`c9feddff`, suite du 2026-12-01 de l'en-tête de `rejeu.sh`) :
- sous RKE2 et Cilium, `TAG_07D` et `ACCORD` sont exigés, avec un refus avant `garder` et le démontage ; `TAG_07D` est refusé
  ailleurs ;
- `entree` est appelée hors de `etape`, après `garder` ;
- le bloc 06 est réduit à S1 amorce, aux entrées de l'hôte, à B3 et à B6, suivis des étapes du script frère ;
- `RESULTATS` est posé par appel, jamais exporté.

La règle de reprise est écrite dans l'en-tête :
- `TAG_07D` neuf, et `entree` rejouée avant le démontage ;
- `scan_grafana` relit les journaux du même TAG, donc reprise à `scan_periodique` au plus tard ;
- `fermeture` et `deb` refusent des PipelineRuns existants ; `builder` purge les siens.

**Banc** ([prédictions](rejeu-go-amont-branchement-predictions.md)). Une copie de `rejeu.sh` tourne sous `env -i`, avec un
`mise` factice et `HOME` déplacé. Passage 1 : 38 OK, 0 KO, comme prédit.

Suite : prédictions du rejeu entier, puis accord de lancement (`TAG_05`, `TAG_07D`, `ACCORD`, `POUSSER_VSA=1`).

**Complément (note de 2026-12-01T14:06:53Z), sur avis du conseiller, lectures seules :**
- **Héritage de `RESULTATS` par les processus fils et les scripts sourcés.** `git grep` sur les `.sh` ne trouve qu'un
  lecteur : `commun.sh` (l. 6). `replay.sh` (l. 566) la pose pour `preuves.sh` hors du rejeu, et le script frère la pose
  pour lui-même.
  - `m5b-rejeu.sh` source `m1b-signature.sh`, `m1b-pipeline.sh`, `m1b-artefact.sh`, `m1b-fermeture.sh`,
    `m1b-construction.sh` et `m5b-republier.sh`. Chacun recharge `commun.sh`, puis remet `R` sur la 05 : avec
    `RESULTATS=05/resultats`, `RJ` reste sur la 05 dans tous ces sous-shells. Les gardes lisent `$R` et aucun script ne
    compare `RJ` à `R`.
  - B3 (`s4b.sh taches_sources sources`) et B6 (`s4a.sh` et `s4d.sh reseau`) ne lancent aucun autre script.
  - La valeur arrive non normalisée (`…/08-trust-plane/../05-rpm-mock/resultats`) ; elle désigne le même dossier.
- **Libellés d'étapes retirés** (`06 (S4c)`, `06 (S4a)`, `06 (S4b)`, `06 (S4d…)`, `06 (S4d3)`, `06 (S6…)`). Hors de
  `resultats/`, ils ne figurent que dans des notes historiques : README de la 05, de la 06, de la 07a, de la 07d et de la 08,
  `docs/03`, `rejeu-s6.patch` (déjà appliqué) et les commentaires de `rejeu-entrees.sh`. Aucun script ne lit
  `## durée 06 (…)`.
- **Limite du banc.** Il ne couvre que l'aiguillage : l'ordre, les variables et les refus. Deux points ne reposent que sur des
  lectures : B3 et B6 appelés seuls, sans `prealables` (bancs G1, B3 et B6), et l'exécution réelle par `mise exec`. Ce risque,
  avec son critère d'arrêt, est à reporter dans les prédictions du rejeu entier.
