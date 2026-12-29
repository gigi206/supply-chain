# Brique 07a : SBOM + Grype hors ligne et porte KEV (partie locale)

Seuil (README, brique 07a) : Syft + Grype avec la base officielle archivée, **sans egress** ; la porte bloque un cas KEV de test.

## Chaîne

| Étape | Outil | Réseau |
|---|---|---|
| Archivage quotidien de la base officielle : `latest.json` et archive téléchargés, **empreinte vérifiée**, puis poussés dans Zot sous `vulndb/grype:<date>` | [`fetch-db.sh`](fetch-db.sh) | Oui (grype.anchore.io), une fois par jour |
| Restauration de la base **par digest**, import dans un cache vierge | `oras pull`, `grype db import` | Non (`unshare -rn`) |
| SBOM de fermeture : referrer CycloneDX de la fermeture Hermeto (brique 03) | `oras discover` / `pull` | Non |
| SBOM de l'artefact : Syft sur le binaire | `syft` | Non |
| Fusion sur une **clé PURL normalisée** (Hermeto écrit `…/chi/v5@v5.2.3`, Syft `…/chi@v5.2.3#v5`) ; composants sans version écartés | [`sbom_merge.py`](sbom_merge.py) | Non |
| Scan, puis prédicat `https://supply-chain.example/scan/v1` avec KEV, EPSS, alias, correctifs et **référence de la base utilisée** | `grype`, [`scan_predicate.py`](scan_predicate.py) | Non |
| Porte : image de test signée et attestée, évaluée avec les **politiques du banc C** | cosign, Conforma, Kyverno | Non (registre local) |

## Résultats ([`bench.sh`](bench.sh), journal : [`resultats/bench.log`](resultats/bench.log))

Syft 1.38.0 et Grype 0.104.1 viennent du nixpkgs 25.11 épinglé (binaires de cache.nixos.org, signatures vérifiées par Nix). La base Grype est en v6.1.10, construite le 28/10/2026 : 196 Mo compressée, 3,2 Go importée.

| Mesure | Résultat |
|---|---|
| Import de la base hors réseau | 167 s |
| SBOM fusionné de sample-app | chi v5.2.3, stdlib Go 1.26.10, marked 16.4.1, plus les modules du projet |
| Scan de sample-app (sans réseau) | < 1 s ; **5 vulnérabilités réelles sur chi v5.2.3** (2 GHSA Medium, 3 GO-2026 non notées), **0 KEV** |
| Scan du cas KEV (même SBOM + log4j-core 2.14.1) | ≈ 1 s ; 13 vulnérabilités dont **2 KEV** (CVE-2021-44228, CVE-2021-45046) |
| **Porte, cas ok** | **PASS** (Conforma et Kyverno) |
| **Porte, cas KEV** | **FAIL** dans les deux moteurs : « KEV sans VEX valide » (GHSA-jfh8-c2jp-5v3q, GHSA-7rjr-3q55-vv33) |

La donnée KEV vient de la base Grype v6 elle-même (`knownExploited`, catalogue CISA). Aucun flux externe n'est consulté au moment du scan.

**Rejeu sur le laptop (29/10/2026)** ([`resultats/bench-laptop.log`](resultats/bench-laptop.log)) : base du 29/10 (v6.1.10) importée hors réseau en **70 s** ; mêmes résultats que dans le cloud, soit 5 vulnérabilités et 0 KEV pour sample-app, 13 dont 2 KEV pour le cas log4j, et une porte PASS / FAIL dans les deux moteurs.

## Constats

- **Import coûteux** (167 s, 3,2 Go) : la plateforme importera chaque base **une fois**, dans une tâche dédiée, vers un volume en lecture seule indexé par le digest de l'archive. Les tâches de scan le monteront sans le modifier.
- **PURL divergents entre outils** pour les modules Go majeurs (≥ v2). C'est une entrée directe du **test négatif sur la correspondance des PURL** (VEX, brique 07b) : un VEX écrit sur un format doit s'appliquer à l'autre.
- Le **PURL du module principal** vient du remote `origin` du dépôt (ici un chemin local) ; sur la plateforme, ce sera l'URL Forgejo.
- **Séparation des clés** : pour rester comparable au banc C, le scan est signé ici avec la clé « chains ». Sur la plateforme, il le sera avec une **clé de scanner dédiée**, vérifiée comme la VSA (ADR 0003 ; constat de sécurité du banc C).
- sample-app a des vulnérabilités réelles mais non KEV sur chi v5.2.3 : la porte les laisse passer (la politique ne bloque que les KEV sans VEX et les paquets malveillants). Elles entreront dans le **score** (brique 07b), et Renovate proposera la montée de version.

## Reproduction

```bash
ORAS_OPTS=--plain-http REG=localhost:5000 WORKDIR=/tmp/db ./fetch-db.sh   # imprime DB_REF
DB_REF=… CLOSURE_REF=localhost:5000/deps/sample-app@sha256:… APP_BIN=…/sample-app \
  REG=localhost:5000 WORKDIR=/tmp/b07 ./bench.sh
```

`CLOSURE_REF` et `APP_BIN` viennent du banc de la brique 03.

## Reste à faire sur le laptop

- Tâches Tekton : import quotidien de la base (CronJob), scan dans une tâche de confiance, prédicat signé par la clé du scanner (brique 08).
- Scan des images et des rpm/deb (qualificatif `distro=` des PURL), puis Grype comme scanner unique sur EL, ce qui reste à documenter (2b-2).

## Suite sur le laptop : scan dans la plateforme (protocole préparé à sec le 04/11/2026 à 18:22 UTC, rien joué)

Le choix revient au propriétaire (« Celui que tu veux ») : la 07a est préparée pendant l'attente de R4 (brique 10). Ce protocole ne touche ni `sc-replay` ni `builds/vsa`. La porte de la 08 n'est modifiée qu'après R5, car `porte_avant` et `porte_apres` comparent ses verdicts.

But : le **contrôle 7** de l'ADR 0000 (« attestation de scan : aucune KEV sans VEX, aucun MAL- ») est **exigé par la porte réelle**, comme le contrôle 6 l'est depuis le 03/11/2026. Le scan est signé par une **clé de scanner dédiée**, distincte de celle de Chains.

### Relevés (04/11/2026, 18:15 à 18:22 UTC, lecture seule)

- **Pas de SBOM dans la plateforme.**
  - `publier-fermeture` (prefetch F2 de la 03) n'affiche que l'empreinte de `bom.json`. Il ne le publie pas : un referrer sur un digest signé par Chains n'a été mesuré que pour le bundle Sigstore.
  - L'image de sample-app part de `FROM scratch` et ne contient qu'un binaire Go. Syft sur l'image ne verra que les modules Go et la stdlib, pas `marked` (npm), qui venait du SBOM de Hermeto au banc.
- **La porte ne sait pas lire un scan.** Le `ec` de la porte vérifie avec `chains.pub` seulement, et `porte.rego` n'a aucune règle de scan. Les règles `scan_present`, `kev_without_vex` et `malicious` existent dans le banc C (`poc/benchmarks/kyverno-seul/conforma/policy/bench.rego`). `ec validate input` existe en v0.10.42, la version épinglée.
- **Où ranger le scan.** R5 de la 10 a montré qu'un bundle rangé dans le dépôt de l'image fait ignorer `.sig` et `.att` par ec et cosign. Il faut un dépôt séparé, comme `builds/vsa/<nom>`. Constat sur Zot : la règle `builds/**` donne le droit de créer (par digest) à `poc-images` et à `poc-replay` **partout** dessous, `builds/vsa/` compris. C'est la clé qui protège l'attestation, pas l'ACL.
- **Base Grype du jour.**
  - Schéma `v6.1.10`, construite le 04/11/2026 à 06:20:59 UTC : c'est le même schéma qu'au banc du 29/10.
  - `latest.json` n'annonce qu'une empreinte. Pas de `.sig` aux chemins évidents (`<archive>.sig` et `latest.json.sig` répondent 404) ; une signature ailleurs n'est pas exclue, c'est à confirmer en G0.
- **Versions.**
  - Épinglées dans `mise.toml` : Grype 0.104.1 et Syft 1.38.0.
  - Amont : Grype v0.121.1 et Syft v1.56.0, du 02/11/2026. Leurs `checksums.txt` sont signés sans clé (`checksums.txt.sigstore.json`).
  - Précédent de vérification d'une signature amont sans clé : `tsa.sh` (cosign, identité et émetteur attendus) ; on ne signe jamais rien avec le Sigstore public.
- **Stockage éphémère allouable.** `sc-confiance` 14,9 Go, `sc-build` 29,9 Go, `sc-stockage` 19,9 Go. La base importée fait 3,2 Go.
- **Référence morte** : la section « Constats » cite « ADR 0003 », mais `docs/adr` ne contient que 0000 et 0001. Le texte est laissé tel quel ; ce relevé vaut correction.

### Décisions à prendre (avant G1)

| # | Question | Options | Recommandation |
|---|---|---|---|
| D1 | **Source du SBOM** (point bloquant) | (a) Syft sur l'image, plus Syft sur la source au commit, lue dans Forgejo (`go.mod`, `go.sum`, `package-lock.json`), fusionnés par `sbom_merge.py` ; (b) `bom.json` de Hermeto publié par `publier-fermeture` dans un dépôt séparé ; (c) Syft sur l'image seule, en acceptant la perte de `marked` | **(a)**. Aucune tâche signée n'est modifiée, et le commit épinglé donne l'intégrité (git vérifie les objets). La construction est hermétique depuis une fermeture vérifiée contre ces mêmes fichiers de verrou. (b) modifie une tâche signée et la liste revue, et oblige à rejouer F2 et F3. (c) perd une dépendance |
| D2 | **Dépôts et comptes de Zot** | `builds/scan/<nom>` avec un compte `poc-scan` qui crée par digest seulement ; `vulndb/**` avec un compte `poc-vulndb` qui pose des tags datés | Oui. Cela modifie `zot.json` et redémarre Zot (accord du propriétaire) |
| D3 | **Import quotidien de la base** (le cluster n'a aucune sortie vers grype.anchore.io) | (a) timer systemd sur `sc-stockage`, comme la décision D1 de la 01, avec `fetch-db.sh` et l'empreinte vérifiée ; (b) lancement à la main depuis l'hôte | **(a)** |
| D4 | **Fraîcheur exigée par la porte** | On retient le scan vérifié le plus récent (`scannedAt`). Il est refusé s'il date de plus de **7 jours**, ou si sa base a été construite plus de **3 jours** avant lui | Ces seuils, ou d'autres fixés par le propriétaire. Effet : chaque rejeu de la 08 refait un scan |
| D5 | **Versions** | (a) garder Grype 0.104.1 et Syft 1.38.0 : même schéma de base, résultats comparables au banc ; (b) passer à 0.121.1 et 1.56.0 | **(a)**, puis montée de version à part (Renovate). Prédit : compatibles avec le schéma v6.1.10, vérifié en G0 |
| D6 | **Moteur du contrôle 7** | (a) cosign vérifie, puis `ec validate input` juge le prédicat avec les règles du banc, reprises et testées ; (b) `grep` sous busybox, comme `vsa.sh` | **(a)** : (b) est fragile sur des tableaux JSON |

### Jalons

| Jalon | Contenu | Touche | Estimation |
|---|---|---|---|
| G0 | Relevés : signature éventuelle de la base. Import à sec de la base du jour par Grype 0.104.1, sur l'hôte et hors réseau (`unshare -rn`), dans `~/.cache/supply-chain-poc/07a`. SBOM de D1 (a) comparé à celui du banc (5 PURL attendus) | Hôte seul (téléchargement de 200 Mo, avec accord) | 0,5 h |
| G1 | Base : compte `poc-vulndb` et dépôt `vulndb/grype` (D2), puis timer sur `sc-stockage` (D3), durci comme celui de S3 de la 01. Preuves : une archive poussée par jour, empreinte vérifiée, contre-épreuve d'une empreinte altérée refusée | Zot, `sc-stockage` | 1,5 h |
| G2 | Image d'outils du scanner : Grype et Syft depuis les archives de release (empreinte, signature des `checksums.txt` vérifiée comme dans `tsa.sh`), cosign v3.1.4, oras, et jq ou python3 pour le prédicat (à trancher en G2). Construction reproductible, comme l'image d'outils de J5, puis copie dans Zot `plateforme/outils-scan` | Zot | 1,5 h |
| G3 | Clé et identité : clé Transit `scanner` (ecdsa-p256, non exportable), politique `scanner-signature` limitée aux trois chemins du client hashivault, rôle JWT lié au seul compte `scan:scanner`. Espace `scan` sur `sc-confiance`, NetworkPolicy d'OpenBao ouverte à cet espace seulement. Calque de J5 (clé `tsa`) | OpenBao, cluster | 1 h |
| G4 | Job de scan (`politique/scan-job.yaml`), sans sortie hors de Zot, Forgejo et OpenBao : base tirée par digest et importée dans un emptyDir (limite 5 Gi), SBOM de D1, scan, prédicat `https://supply-chain.example/scan/v1` (`scan_predicate.py`). Connexion JWT, puis `cosign attest-blob --key hashivault://scanner`, sujet = digest de l'image. Bundle poussé en referrer dans `builds/scan/sample-app` par `poc-scan`. Preuves : 5 vulnérabilités et 0 KEV, comme au banc (base plus récente : nombre à relever), signature vérifiée sur l'hôte, audit d'OpenBao | Cluster, Zot | 2 h |
| G5 | **Après R5 seulement.** Contrôle 7 dans la porte : conteneur `scan` (cosign, avec `scanner.pub` de la ConfigMap), puis `ec validate input` sur le prédicat retenu (D4, D6), avec les règles reprises de `bench.rego` et leurs tests `opa`. **Champs ajoutés en fin de VERDICT** : les positions lues par `preuves.sh`, `bascule.sh` et `replay.sh` ne bougent pas | Porte (ConfigMap, Job) | 1,5 h |
| G6 | Tests négatifs, avec des témoins signés par une clé jetable sous une ConfigMap `porte-temoin`, comme pour les témoins de D6 : KEV (SBOM augmenté de log4j-core 2.14.1), MAL-, VEX expiré, VEX valide (admis), clé étrangère sur la porte réelle, autre digest, scan absent, scan trop vieux. Témoin : image réelle `3a7ca1b1` admise | Porte, Zot (`builds/essai-*`) | 1,5 h |
| G7 | Intégration : étapes ajoutées à `rejeu.sh` de la 08. Journaux du Job et audit d'OpenBao consultables dans Grafana (19b). README, doc 03 et constat dans l'ADR 0000, sans changer les grilles | Dépôt | 1 h |

**Estimation : 10,5 h** (une décision s'impose à partir de 21 h). G0 à G4 peuvent avancer pendant que R4 et R5 de la 10 attendent ; G5 à G7 viennent après R5.

### Effets à connaître

- Zot redémarre une fois en G1 (nouveaux comptes et dépôts). OpenBao gagne une clé et un rôle en G3.
- La porte gagne un conteneur. Une image sans scan récent est refusée : le rejeu de la 08 devra lancer un scan avant la porte.
- La base importée ajoute 3,2 Go temporaires sur `sc-confiance`, et l'archive environ 200 Mo par jour dans Zot.
- Pas de VEX avant la 07b. « KEV sans VEX » veut donc dire, en pratique, « aucune KEV ».

**Décisions du propriétaire (04/11/2026, vers 18:37 UTC, « Go ») : D1 (a), D2, D3 (a), D4 (7 jours et 3 jours), D5 (a), D6 (a), toutes conformes aux recommandations ; G0 lancé.** Prédictions de G0 : [`resultats/g0-predictions.md`](resultats/g0-predictions.md).

**G0 joué le 04/11/2026 (18:39 à 18:42 UTC), conforme** ([prédictions et résultat](resultats/g0-predictions.md), [journal](resultats/g0.log)). Premier passage archivé : un seul KO, dû au contrôle, qui attendait le PURL de chi sous sa forme Hermeto. Résultats :
- la base du jour n'a **aucune signature**, seulement une empreinte ;
- l'import hors réseau par Grype 0.104.1 prend 74 s, pour 3,2 Go ;
- D1 (a) retrouve les 4 dépendances versionnées du banc ; Syft sur l'image seule ne voit pas `marked` ;
- sample-app a 5 vulnérabilités et 0 KEV ; le cas log4j a 2 KEV.

Prochaine étape : G1 (comptes et dépôts de Zot, timer sur `sc-stockage`), avec accord, car Zot redémarre.

**G1 préparé à sec le 04/11/2026 à 18:46 UTC** ([prédictions](resultats/g1-predictions.md)). Ce qui a été écrit :
- `zot.json` (brique 08) : dépôts `builds/scan/**` (`poc-scan`, par digest seulement ; ni `poc-build`, ni `poc-images`, ni `poc-replay`) et `vulndb/**` (`poc-vulndb`, création seulement) ;
- `stockage.sh` : comptes `poc-vulndb` et `poc-scan` ;
- `systemd/` : `base-grype.service`, `base-grype.timer` et `base-grype.sh` ;
- `fetch-db.sh` : ne repousse pas une base déjà archivée, après avoir vérifié l'empreinte ;
- `plateforme.sh` : étapes `g1_oras`, `g1_droits`, `g1_base` et `g1_essai`.

Une décision est ajoutée :
- **D7** : la conservation des bases. Zot tourne avec `gc: false`, 9,7 Go sont libres sur `sc-stockage`, et chaque base fait environ 200 Mo par jour, soit environ 48 jours de marge. Recommandation : pas de rétention dans le PoC (un rejeu de zéro remet à vide), et une alerte de la 19 sur le disque, à prévoir.

`oras` est absent de `sc-stockage` : on y installe le binaire 1.3.6 déjà vérifié en J5, avec son empreinte et sa signature GPG, sans nouveau téléchargement.

**G1 appliqué le 04/11/2026 (19:26 à 19:28 UTC, accord du propriétaire : « Oui »), conforme** ([prédictions et résultat](resultats/g1-predictions.md)) :
- Zot reconfiguré : 9 comptes, `builds/scan/**` et `vulndb/**` ;
- oras 1.3.6 vérifié (GPG et empreinte), puis installé sur `sc-stockage` ;
- droits : 9 essais sur 9 conformes. `poc-images` et `poc-replay` n'écrivent plus dans `builds/scan/`, et une base archivée ne peut pas être remplacée ;
- base du jour archivée sous `vulndb/grype:2026-11-04`, à l'empreinte `ed08c5e3…` ; l'archive tronquée est refusée ;
- timer quotidien actif ; journal lisible dans Grafana.

Un écart de prédiction : `/v2/` répond 200 (lecture anonyme), pas 401. D7, sans rétention, n'est pas encore tranchée : rien ne s'y oppose avant une trentaine de jours.

Prochaine étape : G2, l'image d'outils du scanner.

**G2 préparé à sec le 04/11/2026 à 19:37 UTC** ([prédictions](resultats/g2-predictions.md)) : l'image d'outils du scanner est assemblée sur la base cosign de J5, avec Grype, Syft, oras et `scan-outil`.

**D8, ajoutée** : `scan-outil` réécrit en Go la fusion et le prédicat, parce que l'image n'a pas de python. Mesuré à sec : même JSON que les scripts Python sur G0, binaire reproductible.

**G2 appliqué le 04/11/2026 (19:44 UTC, accord du propriétaire : « Oui », D8 (a) retenue), conforme** ([prédictions et résultat](resultats/g2-predictions.md)) :
- releases de Grype 0.104.1 et de Syft 1.38.0 vérifiées : empreintes de `mise.lock`, signature sans clé du workflow de release sur `main`, contre-épreuve d'identité refusée ;
- image `plateforme/outils-scan@sha256:7eb4f26e…` reproductible (même digest au second assemblage), digest épinglé.

Prochaine étape : G3, la clé Transit `scanner` et l'espace `scan`.

**G3 préparé à sec le 04/11/2026 à 20:00 UTC** ([prédictions](resultats/g3-predictions.md)). Quatre étapes de `plateforme.sh` :
- `g3_cluster` : espace `scan` (`politique/scan.yaml`), NetworkPolicy d'OpenBao et règle `zone-confiance` de la 08, chacune réappliquée seule ;
- `g3_openbao` : clé Transit `scanner`, politiques, identifiants de `poc-scan` dans `kv/scan/zot`, rôles, clé publique exportée ;
- `g3_essais` : refus et connexions croisées comptés, signature vérifiée sur l'hôte ;
- `g3_cosign` : vrai `cosign sign-blob --key hashivault://scanner` depuis un pod de `scan`, sondes réseau, audit des chemins appelés.

Une cinquième étape, `g3_grafana`, relit les journaux du pod et l'audit d'OpenBao à travers Grafana (correction avant exécution, consignée dans les prédictions).

**D9, ajoutée** : les identifiants Zot du job sont lus dans OpenBao, comme en J8, avec deux rôles liés au même compte. `scan-zot` lit les identifiants avec un jeton de 1 min ; `scanner` signe avec un jeton de 5 min pris juste avant la signature. Recommandation : (a). `scanner-signature` a donc quatre chemins, révocation comprise, et non trois.

**G3 appliqué le 04/11/2026 (20:21 à 20:22 UTC, accord du propriétaire : « 1 a, 2 oui, 3 oui », D9 (a) retenue), conforme du premier coup** ([prédictions et résultat](resultats/g3-predictions.md)) :
- clé Transit `scanner` non exportable, rôles `scanner` (5 min) et `scan-zot` (1 min) liés au seul compte `scan:scanner`, identifiants de `poc-scan` dans `kv/scan/zot` ;
- 16 refus et 8 connexions croisées refusées, comptes exacts ;
- vrai `cosign sign-blob --key hashivault://scanner` depuis un pod de `scan`, bundle vérifié sur l'hôte avec [`scanner-cle-publique.pem`](resultats/scanner-cle-publique.pem) ;
- sorties de `scan` limitées à DNS, OpenBao, Zot et Forgejo (Grafana et Internet injoignables) ; OpenBao injoignable sans l'étiquette `app=scan` ;
- journaux et audit lus par l'auditeur dans Grafana.

Le chemin que cosign appelle est `transit/sign/scanner/sha2-256`, et il lit `transit/keys/scanner`. D7 n'est toujours pas tranchée.

Prochaine étape : G4, le job de scan.

**G4 préparé à sec le 04/11/2026 à 20:35 UTC** ([prédictions](resultats/g4-predictions.md)) : job de scan en six conteneurs, un mode de [`politique/scanner.sh`](politique/scanner.sh) chacun. Le scan tourne sans aucun identifiant ; le jeton qui signe est pris après le scan.

`scanner.sh` a tourné dans le système de fichiers de l'image réelle : 5 vulnérabilités, 0 KEV, mêmes identifiants qu'en G0. La lecture de la source demande un conteneur de plus, sur l'image BuildKit, car `outils-scan` n'a pas git. Les refus et l'anomalie du CronJob d'horodatage viennent des témoins de J6, et G1 n'a rien changé à son bilan.

**G4 appliqué le 04/11/2026 (20:38 à 20:40 UTC, accord du propriétaire : « Oui les 2 »), conforme du premier coup** ([prédictions et résultat](resultats/g4-predictions.md)) :
- job de 2 min sur `sc-confiance`, base `vulndb/grype@sha256:13729131…` importée en 103 s, **5 vulnérabilités, 0 KEV**, mêmes identifiants qu'en G0 ;
- attestation signée par la clé `scanner`, sujet `3a7ca1b1…`, publiée par `poc-scan` en referrer dans `builds/scan/sample-app@sha256:23ec3bcf…` ;
- bundle vérifié sur l'hôte, autre digest, autre prédicat et clé de Chains refusés ;
- aucun Secret dans l'espace, audit d'OpenBao sans erreur, journaux et audits lus dans Grafana.

Prochaine étape : G5, le contrôle 7 dans la porte, après R5 de la 10.

**G5 préparé à sec le 04/11/2026 à 21:01 UTC, rien appliqué** ([prédictions](resultats/g5-predictions.md)). R5 mesure la porte avec les fichiers de l'arbre de travail : les fichiers neufs sont donc dans [`politique/porte/`](politique/porte/) et les modifications de la 08 dans [`politique/g5-porte.patch`](politique/g5-porte.patch), appliqué après R5 par `g5_porte`, qui refuse de tourner sans nouvelle VSA dans `builds/vsa/sample-app` (celle du 03/11/2026, `c1bfbcbd…`, ne compte pas).

- **Conteneurs** : `scan-verifier` (initialisation, image d'outils, toujours le code 0) vérifie les énoncés par la clé du scanner ; `scan` (principal, image de la porte) rend la décision avec `ec validate input`.
- **Règles** : elles jugent le scan le plus récent, pas tous les scans (D4). 27 tests sur 27, 17 mutations toutes détectées.
- **Essai sur les images réelles de la porte** : scan réel admis ; sans scan, autre clé, dépôts refusés, KEV, MAL-, scan ou base trop vieux refusés ; entrée absente ou invalide : échec fermé.
- **À valider par le propriétaire** : deux ajouts à D4, `scan.forme` (prédicat incomplet refusé) et le refus d'un scan daté du futur.

Le scan de G4 expire le 11/11/2026 à 20:40:09 UTC. Prochaine étape : `g5_porte`, après R5 de la 10 et avec l'accord du propriétaire.

**Décision du propriétaire (04/11/2026, après 21:05 UTC, réponse « 2 a ») : les deux ajouts à D4 sont retenus**, `scan.forme` et le refus d'un scan daté de plus de 5 min dans le futur.

R5 de la 10 est fini le 04/11/2026 à 22:21 UTC : `g5_porte` n'attend plus que l'accord du propriétaire. Le correctif s'applique toujours à l'arbre après les adaptations d'après R5.

**G5 appliqué le 04/11/2026 (22:25 à 22:28 UTC, accord du propriétaire : « A »), 0 écart du premier coup** ([résultat](resultats/g5-predictions.md)). **Le contrôle 7 est en service dans la porte** :
- image réelle admise, Job réussi, contrôles 6 et 9 inchangés ;
- même digest sans scan refusé (`scan.scan_present`), clé de Chains à la place de celle du scanner refusée, Jobs en échec ;
- journaux lus par l'auditeur dans Grafana ; `controle6` rejoué sur la porte corrigée, 0 écart.

Une image sans scan récent a désormais son Job en échec, et `rejeu.sh` ne lance pas encore de scan : c'est G7. Prochaine étape : G6, les témoins négatifs signés.

**G6 préparé à sec le 04/11/2026 à 22:43 UTC, rien appliqué** ([prédictions](resultats/g6-predictions.md)) : 15 témoins signés par une clé jetable, joués sur un Zot jetable avec le cosign et le ec des images de la porte, tous conformes. Ils couvrent KEV (log4j), MAL-, VEX, fraîcheur, prédicat incomplet, autre digest, clé étrangère, plusieurs scans et referrer illisible. `g6_temoins` écrit dans Zot : il attend l'accord du propriétaire.

**G6 appliqué le 04/11/2026 (22:47 à 22:59 UTC, accord du propriétaire : « A »), 0 écart du premier coup** ([résultat](resultats/g6-predictions.md)) : les 15 témoins sont jugés comme prédit par la vraie porte, l'image réelle reste admise, le bilan du CronJob d'horodatage n'a pas bougé. Prochaine étape : G7, `rejeu.sh`, passage périodique du scan et constat dans l'ADR 0000 ; D7 reste à trancher.

**Décision du propriétaire pour D7 (04/11/2026, « 2 b ») : une rétention réelle, à concevoir**, et non « pas de rétention » que je recommandais. Le code de Zot et un premier passage exploratoire montrent que `gc: true` efface par défaut tout manifeste sans tag, donc l'image réelle : la rétention demande des règles explicites, à mesurer sur une copie du stockage réel avant de toucher à Zot. Prédictions et règles proposées : [`resultats/g7-predictions.md`](resultats/g7-predictions.md). `zot.json` de la 08 porte ces règles, **pas encore appliquées**.

**G7 mesuré à sec du 04/11/2026, 23:50 UTC, au 05/11/2026, 00:22 UTC, rien appliqué** ([résultat](resultats/g7-predictions.md)) : trois Zot jetables sur des copies du stockage réel, blobs vieillis de 30 jours, un balayage complet de 123 dépôts en 32 min.

- **Règles proposées** : 0 écart ligne à ligne avec la prédiction, 0 blob manquant. 19 entrées retirées, 2 tags retirés, 190 Mo libérés. L'image réelle, sa signature, son attestation et ses VSA restent lisibles.
- **À blanc** : 0 entrée modifiée, les mêmes 21 décisions journalisées.
- **Sans règle** : 119 entrées effacées, dont l'image réelle. C'est le défaut de Zot avec `gc: true`, et la raison pour laquelle ces règles ne sont pas facultatives.
- **Un écart** : j'ai prédit 2 dépôts disparus, il y en a eu 3. Un dépôt d'essai déjà vide n'était pas nommé. Cette disparition n'écrit aucune décision au journal d'audit.

Ajouts depuis les prédictions : `g7_grafana` scindée (la lecture de la rétention, `g7_retention`, reste hors de `rejeu.sh`, car `vulndb/grype` n'existe pas au balayage de J2), et rejeu de `controle7` après le passage périodique, car le changement de C1 dans `preuves.sh` n'a jamais été joué. Prédictions de l'application, **sous accord du propriétaire** : [`resultats/g7-application-predictions.md`](resultats/g7-application-predictions.md).

La rétention n'effacera rien de réel avant le 18 ou le 19 novembre : d'ici là, seule cette mesure à sec en répond.

**G7 : décisions du propriétaire du 05/11/2026.** Application de la rétention (« 2 oui »), à 08:18 UTC. **D10 (« A ») : passage périodique du scan, CronJob quotidien à 09:30 UTC sur l'image `3a7ca1b1`.** Une panne du CronJob se traduit par un refus de la porte au bout de 7 jours : elle coûte de la disponibilité, pas de la sécurité, et aucune alerte n'est prévue.

**G7 appliqué le 05/11/2026 (08:18 à 08:53 UTC), du premier coup** ([résultat](resultats/g7-application-predictions.md)) : rétention en service sur le vrai Zot, premier balayage de 30 min sans aucune suppression, 2 dépôts vides disparus comme prédit. CronJob `scan-sample-app` créé, passage manuel réussi avec la base du jour, lisible dans Grafana. Porte conforme avec 2 scans, C2 et C3 toujours refusés. Un écart : 230 Mo de moins que prévu sur `sc-confiance`, non expliqués.

Restent hors de portée : aucune suppression réelle avant le 18 novembre, et `rejeu.sh` n'a pas été rejoué.

**Premier passage planifié réussi le 05/11/2026 à 09:30 UTC** (`scan-sample-app-29897850`, 3 referrers, lisible dans Grafana). Constat consigné dans l'[ADR 0000](../../../docs/adr/0000-assembler-ou-adopter.md), sans changer de note.

**Écart de place expliqué (05/11/2026, 09:34 UTC)** : ce n'est pas le scan, c'est `sc-confiance` qui perd 29 Mo/h, surtout par l'audit de l'API k3s. Audit et journald sont plafonnés, environ 6 Mo/h restent non attribués. Projection, pas une mesure : marge de 835 Mo au-dessus de l'éviction, peut-être consommée vers le 12 novembre. [Détail](resultats/g7-application-predictions.md).

**Additif du 07/11/2026, 19:59 UTC, avant tout push** : le plafond de journald de 282 Mo ne valait que jusqu'au premier redémarrage des VM. Sous RKE2, journald peut occuper jusqu'à environ 2,5 Go sur `sc-confiance`. Lecture tirée du source de systemd, non observée : voir l'additif de 19:56 UTC dans [g7-application-predictions.md](resultats/g7-application-predictions.md).

**G8 préparé à sec le 05/11/2026 (10:40 UTC, rien appliqué)** : alerte de fraîcheur, à soumettre au propriétaire. Prometheus ne voit pas l'état des Jobs ; un timer sur `sc-stockage` mesurera donc ce que la porte exige, la date du dernier referrer de scan et celle de la base, lues en anonyme dans Zot. Trois alertes : `ScanEnRetard`, `ScanBientotRefuse`, `BaseGrypeVieillie`. Script testé depuis l'hôte (nominal, sans referrer, Zot injoignable, 404) ; `promtool` pas encore lancé. Décisions D11 à D13, ordre et effets : [`resultats/g8-predictions.md`](resultats/g8-predictions.md).

**G8 appliqué le 05/11/2026 (10:50 à 10:58 UTC, décisions D11 à D13 du propriétaire, « 1a, 2a, 3a, 4a, 5a »)** : timer `fraicheur-scan` en service, 3 alertes déployées, incident simulé conforme (3 déclenchées, 3 résolues, 6 notifications lues dans Grafana). Un écart de lecture, sans effet sur les règles. Reste à relever le passage du 06/11 ; ni un vrai CronJob en échec, ni le blocage réseau de l'unité, ni `rejeu.sh` n'ont été essayés. Une alerte ne sort pas du PoC : elle se lit dans Grafana. Détail : [`resultats/g8-predictions.md`](resultats/g8-predictions.md).

**Additif du 10/11/2026, 12:26 UTC : `rejeu.sh` rejoué sous RKE2, et relevé de la base pour rpm/deb.** Le propriétaire a choisi « 2 », poursuivre le scan. Rien n'a été lu ni écrit dans le cluster, Zot ou les VM : ce sont des lectures de journaux archivés et de la base importée en G0, sur l'hôte.

- **`rejeu.sh` a été rejoué.** L'affirmation « pas rejoué » ci-dessus, et celle de la ligne Scan de doc 03, sont périmées depuis le 06/11/2026. Les deux reprises à J8 sous RKE2 ont joué toutes les étapes de la 07a (G1, G2, G3, G4, passage périodique, G8, G6), avec 0 KO dans chaque journal :
  - 12:34 UTC : [`rejeu-rke2-reprise-j8.log`](../08-trust-plane/resultats/rejeu-rke2-reprise-j8.log) ;
  - 15:25 UTC : [`rejeu-rke2.log`](../08-trust-plane/resultats/rejeu-rke2.log).

  Ces reprises sont déjà consignées dans la [08b](../08b-rke2/README.md), mais pas ici. G6 apparaît deux fois parce qu'il y a eu deux reprises. Ce n'est pas un rejeu de zéro : les étapes d'avant J8 ont été sautées.
- **Toujours pas prouvé** :
  - le blocage réseau de l'unité `fraicheur-scan` ;
  - la réaction à un vrai CronJob en échec ;
  - le scan des rpm et des deb, parce que les briques 05 et 06 n'ont encore produit aucun paquet dans la plateforme.
- **Relevé de la base pour rpm/deb**, sur la base du 04/11 importée en G0, en lecture seule : [`rpm-deb-releve-base.log`](resultats/rpm-deb-releve-base.log).
  - Il n'y a aucun fournisseur Rocky ; `rhel`, `alma` et `debian` sont présents.
  - La base remplace `rocky` et `rockylinux` par `rhel`. Un rpm de Rocky serait donc jugé sur les données de Red Hat.
  - Debian 13 (trixie) a 60 293 entrées affectées ; Red Hat 9, 31 401.
  - AlmaLinux 9 n'a aucune entrée affectée. C'est non expliqué.
  - Le traitement de cet alias par Grype 0.104.1 n'a pas été lu dans son source : la question « Grype comme scanner unique sur EL » reste ouverte.

*Corrigé à 12:29 UTC, avant tout push, sur relecture du conseiller* :
- **« Un rpm de Rocky serait jugé sur les données de Red Hat » n'est pas établi.** La base remplace `rocky` par `rhel`, mais aucune ligne d'OS ne s'appelle `rhel` : celles de Red Hat s'appellent `redhat` ([complément](resultats/rpm-deb-releve-base-complement.log)). La chaîne `rocky` → `rhel` → `redhat` n'est pas vérifiée : il reste à voir ce que fait Grype 0.104.1.
- **AlmaLinux 9 est expliqué en partie.** Il n'a aucune entrée affectée, mais il a 27 493 entrées non affectées (versions corrigées). Les données d'Alma sont donc rangées autrement que celles de Red Hat (31 401 affectées, 27 368 non affectées). Leur effet sur un scan n'est pas mesuré.
- **Push du 10/11/2026 à 12:20:25 UTC**, oublié dans l'additif de 12:26 :
  - accord : « Oui » ;
  - commits `0aa1a3c..884670b` ;
  - contrôle des secrets OK sur 7 fichiers, dans une copie de travail temporaire retirée ensuite ;
  - branche distante identique à la locale.

**Additif du 10/11/2026, 12:33 UTC : rpm et deb hors ligne, R1 à R6 tenues** ([prédictions et résultat](resultats/rpm-deb-predictions.md)). Choix du propriétaire : « dans l'ordre que tu veux » pour a, b et c ; c passe en premier. Grype 0.104.1 a tourné sur l'hôte seul, hors réseau, sur la base du 04/11, avec des PURL synthétiques d'openssl. Aucun téléchargement ; rien n'a été lu ni écrit dans le cluster, Zot ou les VM.
- Rocky 9.7 et AlmaLinux 9.7 sont jugés sur les données de Red Hat 9 (`redhat:distro:redhat:9`), avec les mêmes 48 vulnérabilités. La version corrigée en garde 20, toutes sans correction publiée par Red Hat.
- Debian 13 est jugé sur ses propres données (38 vulnérabilités).
- **Sans `distro=`, aucune vulnérabilité n'est trouvée, sans aucun avertissement.** Les SBOM de paquets devront porter ce qualificatif, et la porte devra refuser ceux qui ne l'ont pas. Ce point est à reprendre quand les briques 05 et 06 produiront des paquets.
- Grype peut donc servir de scanner unique sur EL, avec deux limites : les errata propres à Rocky ne sont pas utilisés, et le rôle des données d'Alma n'est pas mesuré.
- Le push de 12:31:42 UTC est consigné : accord « 1 oui », commits `884670b..3d5980e`, contrôle des secrets OK sur 5 fichiers dans une copie temporaire retirée ensuite, branche distante identique à la locale. *J'avais annoncé 6 fichiers ; le contrôle en a compté 5.*

*Corrigé à 12:37 UTC, avant tout push, sur relecture du conseiller* (additif de 12:33 UTC et message du commit `d77bbef`) :
- **« Sans aucun avertissement » est faux.** Grype écrit une ligne `WARN` quand il ne connaît pas la distribution, mais `-q` la supprime, et le job réel (`politique/scanner.sh`) utilise `-q`. Le code de sortie reste 0. `--distro rocky:9.7` rattrape un PURL sans qualificatif : 48 correspondances, comme avec `distro=` (S1 réfutée, S2 tenue : [résultat](resultats/rpm-deb-predictions.md)).
- **« Grype peut servir de scanner unique sur EL » va trop loin.** L'essai montre seulement que la correspondance fonctionne quand la distribution est fournie. Pour les briques 05 et 06, une question reste ouverte et n'est pas mesurée : Syft, sur un `.rpm` ou un `.deb` isolé produit par mock ou sbuild, sans `/etc/os-release`, émet-il `distro=` ?
- **« La porte devra refuser » n'est pas une décision.** C'est une proposition au propriétaire, notée **D14** : pour un SBOM de paquets rpm ou deb, la porte refuse un scan dont la `distro` est vide, ou le job passe `--distro` explicitement. À trancher quand les briques 05 et 06 produiront des paquets.
- **Interprétation de « dans l'ordre que tu veux »** (réponse du propriétaire à « lesquelles de a, b et c ») : c est accordé, car il ne touche que l'hôte, et l'ordre m'est laissé. a et b touchent une VM et le cluster : ils attendent chacun un accord nommé.

**Additif du 10/11/2026, 12:47 UTC : filtre réseau de `fraicheur-scan` prouvé ; essai du scan manquant arrêté, car c'est un doublon de la 08c** ([détail](resultats/g8-predictions.md)).
- Avec les filtres de l'unité, Zot passe ; Prometheus et l'API de RKE2 sont bloqués. Sans les filtres, les trois cibles passent. Il y a deux écarts de forme : l'ordre d'affichage de `IPAddressDeny`, et un blocage par dépassement de délai au lieu d'`EPERM`.
- La réaction à un scan manquant était déjà prouvée sous RKE2 du 07 au 09/11, dans la 08c (W1 à W8). La mention « vrai CronJob en échec pas essayé » de cette brique était donc dépassée.
- `scan-sample-app` est suspendu depuis le 10/11 à 12:46:40 UTC, en attendant la décision du propriétaire.

**Additif du 10/11/2026, 12:49 UTC** : sur la décision du propriétaire (« Oui, reprends-le »), `scan-sample-app` a été repris à 12:49:35 UTC. Aucun passage n'a été manqué ; le prochain est attendu le 11/11 à 09:30 UTC ([détail](resultats/g8-predictions.md)).

## Additif du 12/11/2026, 08:58 UTC : deb de la 06, réponse partielle à la question de `distro=`

Mesure de la brique 06 (S6a, relevé 1, [résultats](../06-deb-sbuild/resultats/s6a-predictions.md)), sur l'hôte, hors réseau, avec syft 1.38.0 et grype 0.104.1, et la base de G0.
- Sur le `.deb` isolé de sbuild, syft n'émet pas `distro=` : `pkg:deb/sample-app@1.0.0-1?arch=amd64`, sans espace de noms.
- Pour le binaire Go qu'il contient, extrait de `data.tar`, `distro=` n'est pas nécessaire : 140 correspondances par `github:language:go`, `govulndb:language:go` et `nvd:cpe`.
- **La question reste ouverte pour les paquets de distribution** (rpm de la 05, dépendances deb), ce relevé ne les couvre pas.
- Mesuré aussi : `scan-outil fusion` écarte un PURL sans version, et un SBOM d'artefact vide passe sans erreur (code 0, rien sur la sortie d'erreur).

**Additif du 12/11/2026, à partir de 14:45:38 UTC : replanification de G7 après S5b préparée à sec (« Oui, prépare-la »), NON LANCÉE.**
- S5b, avancé au 13/11, recrée Zot : la tâche `supply-chain-g7-premiere-suppression` du 21/11 ne vaudra plus.
- [`g7-replanifier.sh`](g7-replanifier.sh) relèvera après S5b, en lecture seule :
  - le démarrage de Zot et sa configuration de rétention, comparée au dépôt ;
  - les dates des blobs de `builds/scan/**` et de `vulndb/grype`.

  Il calculera ensuite la nouvelle heure de la tâche. Le calcul, rejoué sur les chiffres du 06/11, retrouve le plan d'alors (balayage le 21/11 à 15:14:56 UTC).
- Procédure, prédictions G1 à G4 et brouillon de la consigne : [`resultats/g7-replanification.md`](resultats/g7-replanification.md).
- La tâche planifiée n'est pas modifiée. Elle sera désactivée au lancement de S5b, sur le même accord.

**Additif du 12/11/2026, à partir de 14:50:52 UTC : deux défauts de `g7-replanifier.sh` corrigés avant tout accord, NON LANCÉ.** Un dossier absent arrêtait l'étape sans message, et `/var/lib/zot` était écrit en dur. Essai hors cluster conforme, trois cas : [`resultats/g7-replanification.md`](resultats/g7-replanification.md).

**Additif du 14/11/2026 (note de 2026-11-14T20:43:27Z) : relevé de replanification lancé (point 2), code 0.** « Oui, lance-le », de 20:42:30 à
20:42:31 UTC ([journal](resultats/g7-replanifier-releve.log)). Zot démarré le 13/11 à 12:17:25 UTC ; plus ancien blob de
`builds/scan/**` le 13/11 à 12:41:47 UTC (`builds/scan/essai-07a`, dépôt non prédit) ; **tâche proposée le 28/11/2026 à 13:02:25 UTC**
(calcul). G1 à G6 tenues. Relevé en passant : le push du blob vide `{}` par `pousser_vsa` de la 06 a changé sa date de modification
dans tous les dépôts (mécanisme non vérifié). Détail : [`resultats/g7-replanification.md`](resultats/g7-replanification.md).
Points 3 et 4 (prédiction, consigne et tâche replanifiée) : à faire, chacun sur accord.

**Note du 14/11/2026 (2026-11-14T20:52:18Z), rien n'est réécrit :** l'heure « tâche proposée le 28/11/2026 à 13:02:25 UTC » de l'additif précédent ne vaut plus. Le balayage du 14/11 a commencé à 12:45:50 UTC et fini à 13:22:29 UTC (journal de Zot, [résumé](resultats/g7-balayage-14-11.log)) : le modèle « démarrage + k × 24 h » est réfuté, et les premières suppressions de scans sont attendues dès le balayage du 27/11. Heure de la tâche à fixer après un second balayage (15/11). Détail : [`resultats/g7-replanification.md`](resultats/g7-replanification.md).

## Additif du 20/11/2026 (2026-11-20T18:58:47Z UTC) : rpm de la 05 et `distro=`, réponse pour le rpm

Mesure hors réseau sur l'hôte ([`rpm-distro.sh`](rpm-distro.sh), [prédictions et résultat](resultats/rpm-distro-predictions.md), RD1 à RD8 tenues). Les entrées sont le rpm `sample-app` de la 05 (cascade M1b, `864d55f4…`) et trois rpm Rocky de la fermeture tirée de Zot, tous contrôlés par sha256.
- **Syft 1.38.0 n'émet pas `distro=` sur un `.rpm` isolé**, comme sur le `.deb` isolé de la 06. Le PURL porte `epoch` et `upstream`, mais ni espace de noms ni `distro`.
- Sans `--distro`, grype 0.104.1 ne trouve aucune correspondance, avec un code 0 et rien sur la sortie d'erreur. Avec `--distro rocky:9.7`, il en trouve sur les données de Red Hat 9 : `openssl-libs` 49 (CVE-2026-9076 comprise), `zlib` 1, `glibc` 19. Pour `sample-app`, il n'en trouve aucune, avec ou sans `--distro`.
- **La question des 10 et 12/11 est close pour le rpm isolé** : réponse non. **D14 reste à trancher** par le propriétaire : la mesure montre que la branche « refuser » refuserait tous ces SBOM, et que la branche « `--distro` » suffit à les juger.
- Non mesuré : le binaire Go du rpm, un SBOM fait sur la racine de construction, et un scan de rpm dans la plateforme.

**Note du 20/11/2026 (2026-11-20T19:03:57Z UTC), correction de l'additif de 18:58:47 UTC** (rien n'est réécrit) : la lecture de D14 y était fausse.
- La `distro` de D14 est le champ du résultat de grype : vide sans `--distro`, `rockylinux 9.7` avec. Les deux branches sont compatibles.
- Pour `sample-app`, le scan du rpm seul est vide avec ou sans `--distro` : aucun module Go n'est catalogué. Le binaire Go extrait du deb de la 06 donnait 140 correspondances.
- Détail : [prédictions et résultat](resultats/rpm-distro-predictions.md), correction de 2026-11-20T19:03:57Z.

**Additif du 20/11/2026 (2026-11-20T19:09:44Z UTC), G7** : le relevé du balayage du 15/11 est commité ([`g7-balayage-15-11.log`](resultats/g7-balayage-15-11.log), décision du propriétaire).
- Loi B retenue sur un intervalle : un balayage commence 24 h et 5 s après la fin du précédent. Les balayages dérivent donc vers le soir.
- Le journal de Zot ne garde qu'environ 14 h.
- Le point 3 est révisé : une lecture par balayage (20/11, 24/11, 27/11, 28/11), et H4 révisée (le premier scan du deb serait supprimé le 28/11, marge d'environ 35 min). Le rejeu de M5b attend la lecture du 28/11.
- Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T19:09:44Z.

**Note du 20/11/2026 (2026-11-20T19:13:11Z UTC), correction de l'additif précédent** : « le rejeu de M5b attend la lecture du 28/11 » est une proposition, pas un fait.
- Les lignes de Zot seraient aussi dans Loki pendant 720 h, d'après la configuration. Ce n'est pas mesuré.
- L'absence de redémarrage de Zot depuis le 13/11 n'est pas vérifiée.
- Inventaire des poussées de scan des 13 et 14/11 : rien de plus que H1, H2 et le scan du deb.
- Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T19:13:11Z.

**Additif du 20/11/2026 (2026-11-20T19:26:42Z UTC), G7, lecture de B20** : la prédiction n'est pas tenue.
- Zot a redémarré le 19/11 à 20:24:46 UTC, au passage de `stockage.sh zot` qui a posé le compte `poc-lien` de la 09. La rétention n'a pas changé.
- La projection depuis le 13/11 ne vaut plus : aucun balayage entre 11:00 et 19:30 UTC le 20/11.
- Les lignes de `zot.service` sont dans Loki.
- Le script passe en v2, pour lire Loki seul, et la lecture du 19/11 est prédite (BD1 à BD4).
- Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T19:26:42Z.

**Additif du 20/11/2026 (2026-11-20T19:28:08Z UTC), G7, lecture du 19/11 dans Loki** : un balayage part au démarrage de Zot (BD1 tenue).
- Le dernier balayage a fini le 19/11 à 21:03:47 UTC, avec 7 décisions `keep`.
- Nouvelle projection, calculée : premières suppressions réelles au balayage n°8, le 28/11 vers 01:52 UTC ; premier scan du deb au n°9, le 29/11 vers 02:31 UTC. Tout redémarrage de Zot remet ce calendrier à zéro.
- Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T19:28:08Z.

**Additif du 20/11/2026 (2026-11-20T19:32:31Z UTC), G7, lectures Loki des balayages passés** (L13 à L19, tenues) :
- la loi B tient sur six intervalles, à 2 à 19 s près ;
- le balayage de démarrage du 13/11 explique l'écart du 14/11 ;
- la durée croît avec le nombre de dépôts (1732 à 2407 s).

Projection, calculée : premières suppressions réelles le 28/11 entre 01:37 et 02:52 UTC, scan du deb le 29/11 entre 02:16 et 03:36 UTC. Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T19:32:31Z.

**Additif du 20/11/2026 (2026-11-20T20:08:18Z UTC), G7, point 4 préparé à sec, RIEN N'EST PLANIFIÉ** :
- [`g7-etat.sh`](g7-etat.sh), en lecture anonyme de Zot, relève l'état avant les premières suppressions ([journal v2](resultats/g7-etat-avant-2.log)) :
  - E1 à E11 sont tenues, sauf E3 : il y a 8 scans de deb, et non 7, dont 3 pour le deb 1.0.0-1 ;
  - 37 manifestes et 75 blobs répondent en 200 ;
  - le premier scan du deb a été créé le 14/11 à 21:01:35 UTC ;
  - le deb 1.0.0-1 garde des scans jusqu'au balayage n°11 (1/12), d'après le calcul.
- Une seule lecture Loki après le n°9 suffit. Il y a trois options de tâche ; leur choix dépend de la date du rejeu de M5b.
- Détail : [`g7-replanification.md`](resultats/g7-replanification.md), notes de 19:58 à 20:08 UTC.

**Additif du 20/11/2026 (2026-11-20T20:24:27Z UTC), G7, point 4 : tâche posée.** Décisions du propriétaire : « Après le n°9 » pour le rejeu de M5b, et « Oui, une tâche ».
- La tâche `supply-chain-g7-premiere-suppression` lira, en lecture seule, les balayages n°2 à n°9 et l'état après les suppressions, le 29/11 à 05:40 UTC.
- Elle n'exécute que `g7-balayage.sh` v3 et `g7-etat.sh` v2, contrôlés par sha256.
- Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T20:24:27Z.

**Additif du 20/11/2026 (2026-11-20T21:28:28Z UTC) : Konflux et TPA comparés à cette brique, et demande du propriétaire sur les CVE et le VEX.** Question : « compare ce que konflux fait pour le tpa qu'il envoie le sbom à redhat vs ce qu'on fait avec grype ». Puis, verbatim : « Il faudrait faire mieux, les cve trouvées et les failles réelles (VEX) ».

**Lu chez Konflux** (API publique de GitHub) :
- tâche buildah 0.14.2 (`f18fef21…`) : mobster fusionne les SBOM syft de l'image et de la source, et celui de Hermeto (`--from-hermeto`) ;
- `konflux-test-tasks` au commit `8c78a751`, `clair-scan` 0.4 (`aa51ccc3…`) : Clair, avec une image `clair-in-ci:v1` à tag flottant, mise à jour chaque jour ; rapport attaché à l'image ;
- `conforma/policy` au commit `5369b1df`, `release/cve` (`bc699a18…`) : règles bloquantes ou non selon la gravité, avec un délai de grâce ;
- `release-service-catalog` au commit `785d4c2d`, `rh-advisories` (`95d7a1f6…`) et `collect-tpa-params` (`f09d4854…`), puis mobster (`augment-component-sboms-ta` 0.3, `11fbda77…`) : à la release, les SBOM sont enrichis et envoyés à Atlas et à S3. Le serveur vient de la configuration (`atlas.server` « stage » ou « production », ou une ConfigMap du cluster) ;
- README de `guacsec/trustify` (`b75b5af8…`) : SBOM, avis (Red Hat, GHSA, NVD, OSV) et VEX dans un même système. Que TPA soit Trustify est déduit, pas lu. Trustify est « n/d » dans `docs/04`.

**Chez nous** :
- le SBOM fusionné est **effacé après le scan** (`politique/scanner.sh`, `rm … sbom.json`). Seul le prédicat de scan signé est publié. La publication du `bom.json` de Hermeto par la fermeture n'a pas été cherchée ;
- la porte bloque les KEV sans VEX, les paquets malveillants, et un scan ou une base trop vieux. Elle n'a **aucun seuil de gravité** ;
- **aucun VEX** : « KEV sans VEX » veut dire « aucune KEV » (cf. plus haut).

**Demande du propriétaire** : voir les CVE trouvées, et celles qui restent réelles après VEX. `docs/02` prévoit les SBOM et les VEX comme attestations, une projection Dependency-Track en phase 2c, et l'ADR 0004 (VEX) en phase 3. **Aucune décision** : une carte de la 07b, préparée à sec, dira son périmètre, son estimation et ses couplages avec G7. Le contenu de la 07b n'est pas encore relu.

**Additif du 20/11/2026 (2026-11-20T21:53:35Z UTC) : carte de la 07b préparée à sec, rien n'est posé** ([carte](resultats/07b-carte.md)), en réponse à « Il faudrait faire mieux, les cve trouvées et les failles réelles (VEX) ».
- Le prédicat de scan signé garde déjà les CVE trouvées (gravité, EPSS, KEV, correctif), mais aucune n'est visible dans Grafana. Aucun prédicat réel n'écrit `vex`, et le champ `malicious` est toujours vide.
- grype 0.104.1 lit les VEX OpenVEX et CSAF (`--vex`) et range les correspondances écartées dans `ignoredMatches`. C'est lu dans le code au tag, pas essayé.
- Trois tranches proposées : CVE trouvées dans Grafana depuis les prédicats signés ; VEX à blanc sur un Zot et une clé jetables ; prédicat et porte (accord).
- Six choix à faire par le propriétaire, sans recommandation à ce stade. Estimation neuve : 10 h, décision à 20 h.
- Incohérence signalée : d'après `docs/00`, Dependency-Track, la projection prévue, ne lit ni OpenVEX ni CSAF, les deux formats de l'ADR 0004.

**Additif du 20/11/2026 (2026-11-20T22:00:16Z UTC), G7 : balayage n°1 lu.** **N1 tenue.** Début 2026-11-20T21:04:02.67884562Z, 8 décisions de rétention, Zot non redémarré : oui. Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T22:00:16Z.

**Additif du 20/11/2026 (2026-11-20T22:01:01Z UTC), G7 : v3 de `g7-balayage.sh` appliquée et essayée.** **V1 à V3 tenues.** La v3 est l'empreinte que lira la tâche du 29/11. Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-20T22:01:01Z.

**Additif du 21/11/2026 (2026-11-21T22:32:43Z UTC), G7 : balayage n°2 lu.** **N2 tenue.** Début 2026-11-21T21:46:12.828014177Z, dans la plage de la loi B, 9 décisions `keep`, aucune suppression, Zot non redémarré. Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-21T22:32:43Z.

**Additif du 23/11/2026 (2026-11-23T12:55:48Z UTC), G7 : redémarrage de sc-stockage, chaîne recalée.** n°3 lu dans Loki (22:30:00 à 23:08:30, dans la plage prédite) ; Zot redémarré avec la VM le 23/11 (lignes reprises à 08:33:10), balayage au démarrage fini à 09:16:20 : hypothèse « Zot non redémarré » réfutée, heures des n°4 à n°9 caduques. Projection (calcul) : balayages le matin, premières suppressions de `sample-app` le 28/11 vers midi, du deb le 29/11 après 12:20, après la tâche de 05:40 ; tâche non modifiée, à replanifier sur accord. Détail : [`g7-replanification.md`](resultats/g7-replanification.md), note de 2026-11-23T12:55:48Z.

**Additif du 23/11/2026 (2026-11-23T13:53:59Z UTC), 07b, pièce 5 préparée dans le dépôt.** `politique/scanner.sh` (mode `vex`, lecture des VEX dans `builds/vex/**`) et `OUTILS_SCAN_DIGEST` = `b799feda…` (image `outils-scan` de la pièce 3) sont reportés du patch `07b-t3` dans le dépôt ; le patch est régénéré sans eux. **Non posés** : le cluster garde l'ancien scanner jusqu'à `piece5-pose.sh pose`, sur accord, après le relevé du 24/11. Limite : un rejeu de zéro serait KO à `g2_image` jusqu'au report de `outil/main.go`. Détail : [carte de la 07b](resultats/07b-carte.md).

**Additif du 23/11/2026 (2026-11-23T20:30:47Z UTC), 07b : état après les poses et le rejeu de zéro.** Rien n'est réécrit au-dessus. Tout est tiré des notes datées de la [carte de la 07b](resultats/07b-carte.md).

- **Pièce 5 posée** ([pose](resultats/piece5-pose-pose.log), 14:38:55 à 14:38:56 UTC, tenue) : `scanner.sh` neuf (`7251df15…`) et image `b799feda…` dans les deux CronJob. [Scan lancé à la main](resultats/piece5-scan-manuel.log) (14:40:19 à 14:42:42 UTC) : 16 OK, signé et publié, bloc `vex` vide, préfixes de la veille plus `VEX`. L'additif de 13:53:59Z (« non posés ») est donc périmé.
- **Pièce 9** : patch `07b-t3` reporté dans le dépôt (note de 14:43:12Z) ; `scan-outil` reconstruit = `7dde1a8e…`, celui de l'image en service.
- **Pièces 6 et 7 posées** (note de 14:45:28Z) : [porte](resultats/piece6-pose-pose.log) servie avec `vex_age_max_jours` 30 et statuts `[not_affected]` ; `entrees-scan` neuf, [`verif`](resultats/piece7-verif.log) tenue, 44 séries.
- **Rejeu de zéro** : intégration de la 07b à sec (note de 14:59:26Z, commit `c73abe6e`), puis rejeu [`plateforme-1`](../08-trust-plane/resultats/rejeu-plateforme-1.log) (note de 16:53:47Z). `g2_image` redonne `b799feda…` sous le tag `-vex` : la limite « rejeu KO à `g2_image` » de l'additif de 13:53:59Z est levée et mesurée. « 07b (clé VEX) » et « 07b (accès VEX) » sont tenues ([clé](resultats/vex-openbao-cle_vex-rejeu-plateforme-1.log), [accès](resultats/vex-openbao-acces_vex-rejeu-plateforme-1.log) : politique `vex-signature`, `userpass` du propriétaire). La clé VEX est neuve : `resultats/vex-cle-publique.pem` a la SPKI `d0a12faa…` (fichier `04967fbe…`, relu à 20:30:47Z).
- **Reprise du bloc 06** (note de 20:14:03Z, [résultat](../06-deb-sbuild/resultats/reprise-06-rejeu-23-11-predictions.md)) : S6a garde `vex.pub` = clé neuve ; le scan du deb porte la ligne `VEX|` avec 0 énoncé ; « 07b (entrees-scan, pose) » écrit 44 séries.

**Ce que le rejeu rend caduc dans ce README** :
- Zot et OpenBao sont recréés. Les projections de G7 de l'additif de 12:55:48Z (suppressions les 28 et 29/11) portent sur un Zot détruit : sans objet. `releve_24` porte sur la plateforme d'avant : sans objet. Aucune tâche planifiée n'est active (liste relue le 23/11 entre 20:30:19 et 20:30:47 UTC, toutes désactivées).
- [`vex-pub.sh`](vex-pub.sh) (pose du matin, hors rejeu) épingle encore l'ancienne SPKI `2b81df72…` (l. 32). Lu dans le code, non lancé : ses contrôles de SPKI échoueraient sur la clé neuve. Il n'est pas un préalable de la pièce 8 : `signer-vex.sh` signe par `hashivault://vex`.

**Non mesuré depuis le rejeu** : aucune signature par `hashivault://vex` avec le `userpass` du propriétaire sur la clé neuve (le mode `REJEU` refuse `essai` ; l'essai de la pose du 22/11 portait sur l'ancienne clé).

**Reste à la 07b** : la pièce 8 (premier VEX réel, contenu au propriétaire). Un VEX signé est perdu par un rejeu de zéro (Zot et OpenBao recréés) : tout rejeu d'un trait doit donc passer avant. Restent aussi l'ADR 0004, « À rédiger », et la clôture de la brique.

**Additif du 23/11/2026 (note de 2026-11-23T23:40:07Z) : après le rejeu `un-trait-1`.** La reprise ([résultat](../08-trust-plane/resultats/rejeu-un-trait-1-predictions.md)) a recréé la clé VEX : **SPKI `aeef0a8c482be447…`** (au lieu de `d0a12faa…`), `resultats/vex-cle-publique.pem` réécrit et commité ; clé du scanner `007f233f…`. G2 redonne `b799feda…` ; `vex.pub` de `scan-config` est la clé neuve ; 44 séries de `entrees-scan`. **Relevé sur le vrai Zot, en lecture seule** ([journal](resultats/vex-gabarit-zot.log), [script](resultats/vex-gabarit-zot.sh), 10 cas, 0 écart) : `vex-gabarit.sh` lit les scans signés de sample-app (6 entrées, 0 KEV) et du deb (67 entrées, 0 KEV) ; un témoin jamais signé, rempli à partir d’un gabarit de sample-app, est accepté par `signer-vex.sh verifier`, et le gabarit brut est refusé. Aucun VEX publié sur sample-app (deb non interrogé). Depuis l’hôte, le registre se lit par `192.168.161.13:5000` : avec `sc-stockage.poc.test`, nom non résolu, `vex-gabarit.sh` répond « aucun scan signé vérifié ». La pièce 8 attend le contenu du propriétaire.

**Additif du 24/11/2026 (note de 2026-11-24T09:33:41Z) : pièce 8 faite.** Premier VEX réel, [`vex/sample-app-3a7ca1b1.json`](vex/sample-app-3a7ca1b1.json) : brouillon de la session sur des faits mesurés sur le binaire signé ([journal](resultats/piece8-binaire-4.log)), validé par le propriétaire, auteur « Ghislain LE MEUR » ; 5 énoncés `not_affected` (`vulnerable_code_not_present`) sur chi 5.2.3. Signé sur accord nommé par [`piece8-signer.sh`](piece8-signer.sh) (`hashivault://vex`, `userpass` du propriétaire : **la signature sur la clé neuve `aeef0a8c…` est désormais mesurée**), publié en referrer `builds/vex/sample-app@sha256:fbf5d0bf…` ([journal](resultats/piece8-signer-signer-sample-app-3a7ca1b1.log), 15 cas, 0 écart) ; échéance 2026-12-24T08:49:43Z. Au scan du calendrier de 09:30 ([journal](resultats/piece8-apres-scan.log), 8 cas, 0 écart) : `SCAN|…, 6 vulnérabilités, 0 KEV, 5 écartée(s) par un VEX`, visible dans Grafana. Non couverts : `GO-2026-6859` (stdlib 1.26.10) et le deb (67 entrées). **Reste à la 07b** : l'ADR 0004 (trois questions au propriétaire) et la clôture de la brique.

**Additif du 24/11/2026 (note de 2026-11-24T16:15:17Z) : ADR 0004 tranché, tableau posé.**
- **Réponses du propriétaire** aux trois besoins de l'[ADR 0004](../../docs/adr/0004-vulnerabilites-vex.md) : Dependency-Track « Reporter en fin », « Des comptes, pas de score », KPI « 3a couverture entrées » et « 3b couverture KEV », « Oui, un tableau ».
- **Mesure avant les questions** ([journal](resultats/adr0004-cvss.log)) : la sortie de Grype porte un CVSS, en versions 3.1 et 4.0 mélangées.
- **Tableau « Vulnérabilités et VEX »** : posé dans Grafana, provisionné par la 19b, en lecture seule (banc 17 cas, contrôle 7 cas, 0 écart).
- **Cible des séries** : basculée de `3a7ca1b1` vers `f5e6bcb0` par la 07c, avant la pose.
- Détail dans la [carte de la 07b](resultats/07b-carte.md).
- **Reste à la 07b** : le statut de l'ADR 0004, décision du propriétaire, et la clôture de la brique.

**Additif du 24/11/2026 (note de 2026-11-24T16:29:49Z) : 07b close.**
- **Décision du propriétaire** : « Clore maintenant », après l'acceptation de l'ADR 0004 (« Oui, Accepté »).
- **Résultat** : la demande du 20/11 (« les cve trouvées et les failles réelles (VEX) ») est tenue pour sample-app et le deb, dans le tableau Grafana « Vulnérabilités et VEX ».
- **Réserves** : voir la [carte](resultats/07b-carte.md), dernière note.
- **Heures** : au plus 16 h 00 min 19 s, pour 10 h estimées.

## Décision D14 (01/12/2026, 2026-12-01T23:12:05Z)

Décision du propriétaire « Reporter au scan rpm », verbatim, sur la question « Que retient-on pour D14 (SBOM de paquets rpm ou deb sans distro) ? » (choix proposés : reporter au scan rpm, `--distro` par le job, les deux, refus seul). **D14 est reportée au premier scan de rpm dans la plateforme** ; elle reste une réserve nommée de la 07a.

État lu dans le code le 01/12/2026, non mesuré :
- [`politique/scanner.sh`](politique/scanner.sh) ne connaît que `NATURE=image` et `NATURE=deb` ; pour le deb, Syft lit le contenu extrait de `data.tar` (le binaire Go, jugé sans `distro`) ; aucun scan de rpm, aucun `--distro` ;
- ni le prédicat de scan ([`outil/main.go`](outil/main.go)) ni la porte ([`politique/porte/scan.rego`](politique/porte/scan.rego)) ne lisent `distro`.

Prix noté pour la reprise : la branche « refus » demande un champ neuf dans le prédicat (image `outils-scan` reconstruite, tâche re-signée) et une règle de porte bornée aux SBOM qui contiennent des composants `pkg:rpm` ou `pkg:deb`, faute de quoi elle refuserait le scan du deb en service ; seule, elle refuserait tous les SBOM de rpm isolés (mesure du 20/11). La branche « `--distro` » n'a rien à appliquer tant qu'aucun scan de rpm n'existe.

## Clôture (02/12/2026, 2026-12-02T06:54:42Z)

Décision du propriétaire « Clore avec réserves », verbatim, sur la question « Que fait-on de la 07a ? » (choix proposé : clore avec réserves, ou garder ouverte). **La 07a est close, seuil atteint avec réserves.**

- **Seuil** :
  - Syft + Grype avec la base officielle archivée : sur banc le 28/10, base restaurée par digest et importée dans un cache vierge ([`resultats/bench.log`](resultats/bench.log)) ; sur la plateforme au rejeu du 01/12, base `vulndb/grype@sha256:be0ff825…` archivée, empreinte vérifiée contre le `latest.json` du même hôte (intégrité, pas authenticité), archive tronquée refusée (`g1_essai`), puis scan signé de `f5e6bcb0` (`g4_scan` : 5 vulnérabilités, 0 KEV) ([`rejeu-go-amont-1-reprise-2.log`](../08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log)) ;
  - sans egress : sur banc, sous `unshare -rn` ; sur la plateforme le 01/12, depuis un pod `app=scan`, Internet (1.1.1.1) et Grafana injoignables (`g3_cosign`, fin à 2026-12-01T17:56:03Z) ; l'archivage quotidien de la base sort vers l'amont, par conception ;
  - la porte bloque un cas KEV de test : sur banc, log4j 2.14.1 refusé par Conforma et Kyverno ; sur la plateforme le 01/12 (`g6_temoins`, 2026-12-01T18:01:37Z), Job de la porte en service avec la ConfigMap `porte-temoin` (clé publique jetable à la place de celle du scanner) : 15 cas, 0 écart, témoin KEV refusé `scan.kev_without_vex` ([prédictions de G6](resultats/g6-predictions.md)) ;
  - bloc 07a du rejeu du 01/12 : 18 étapes de `g1_oras` à `g6_temoins`, toutes en code 0, aucun `KO` (le seul `KO` du journal, au scan du deb hors de ce bloc, est expliqué : [`rejeu-go-amont-predictions.md`](../08-trust-plane/resultats/rejeu-go-amont-predictions.md), ligne 321).
- **Depuis** : 07b close le 24/11 ([carte](resultats/07b-carte.md)) ; VEX re-signés après le rejeu du 01/12 (`062508ec`) ; D14 reportée au premier scan de rpm (section ci-dessus).
- **Réserves** :
  - D14 reportée ; aucun rpm scanné dans la plateforme ; `distro=` des paquets de distribution non traité (le deb est jugé par son binaire Go) ;
  - aucune suppression réelle par la rétention de Zot observée (mesurée sur des copies ; observation abandonnée sur « Ne plus attendre », le 23/11) ;
  - marge d'audit de `sc-confiance` sous RKE2 non mesurée ;
  - « Grype seul scanner sur EL » non documenté (errata de Rocky non utilisés, rôle des données d'Alma non mesuré) ;
  - ~~VEX à renouveler avant leur échéance du 31/12/2026~~ : renouvelés le 29/12 sur « Oui, les 5 énoncés » (image `7ff011e0`, deb `1ed2bcac` ;
    note de 2026-12-29T22:32:24Z) ; prochaine échéance le 28/01/2027 vers 17:25 UTC ;
  - SBOM fusionné effacé après le scan, non publié ; porte sans seuil de gravité ; `-q` masque l'avertissement de Grype sur une distribution inconnue ;
  - empreinte de la base lue dans le `latest.json` du même hôte : intégrité seulement ;
  - sortie Internet sondée depuis un pod `app=scan`, pas depuis le Job de scan ; blocage par délai dépassé, absent de Grafana (J7 de la 19b) ;
  - [`vex-pub.sh`](vex-pub.sh) épingle encore l'ancienne SPKI `2b81df72…` (ligne 32 ; lu, non lancé) ;
  - aucun passage planifié de l'archivage ni du scan relevé depuis la fin du rejeu du 01/12 ;
  - Dependency-Track rangé en fin de projet.
- **Effort : non mesuré** : estimation 1 pw au README racine, 10,5 h pour G0 à G7 avec décision à 21 h ; les durées du rejeu ne sont pas un effort : la règle des 2× ne peut pas être jugée.
