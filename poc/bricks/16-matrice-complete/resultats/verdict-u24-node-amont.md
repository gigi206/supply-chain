# Brique 16, Ubuntu 24.04 : grille du verdict de Node.js amont au doc 04 (préparée à sec)

Écrite le 10/12/2026, à partir de 23:42:37Z (`date -u`), après N1 ([`u24-node-n1-predictions.md`](u24-node-n1-predictions.md), résultat). **Lecture locale seulement** : toutes les mesures citées sont dans les journaux de N1 ou dans le cache `~/.cache/supply-chain-poc/16/u24-node/` (données de tiers, hors git). Aucune requête.

## Objet

Le projet **Node.js amont** : dépôt `nodejs/node`, archives de `nodejs.org/dist`, ligne choisie en N2 (second envoi). Usage prévu : dans le **chroot de build de noble seulement**, pour exécuter `cd web && node build.mjs` ([`debian/rules`](../debian12/packaging/debian/rules), ligne 18). Il est sur le chemin critique de la cible Ubuntu 24.04 ; il n'est pas livré dans le deb. Ce verdict ne touche ni le nodejs de Debian (trixie, bookworm), ni celui de noble (« Risqué », additif de la ligne 155).

**Portée** : le verdict couvre `nodejs/node` et son binaire `node`. Le contenu de l'archive n'est pas lu (inconnue 4 du cadrage, lue en N3) ; si elle embarque npm ou corepack, ce sont d'autres projets, non évalués ici : en N3, soit seul le binaire `node` entre au chroot, soit npm et corepack reçoivent leur propre évaluation.

## Grille du doc 04 (§1), case par case

| Critère | Mesure | Source |
|---|---|---|
| release ≤ 6 mois | **tenu** : v26.15.0, v24.24.0 et v22.24.0 publiées le 2026-12-07 (3 jours au relevé) | [journal `reseau`](u24-node-n1-reseau.log), lignes 10 à 16 |
| commits sur 90 jours | **tenu** : plafond de 1 000 commits atteint en 56 jours : dates de **committer** du 2026-10-15T13:26:51Z au 2026-12-10T22:18:41Z (le filtre `since` de l'API porte sur cette date ; le « 2026-10-04 » de P8 en N1 était la date d'**auteur** du dernier commit, erratum ci-dessous) (du 2026-10-04 au 2026-12-10) ; Scorecard `Maintained` 10 | P8 de N1 ; `scorecard.json` (cache) |
| ≥ 3 contributeurs, ≥ 2 employeurs | contributeurs **tenu** : 166 adresses d'auteurs, 154 comptes GitHub distincts sur les 1 000 commits (31 commits de comptes de type robot, 71 d'auteurs en `iojs.org` dont le nom contient « bot », de type « User »). Employeurs **non mesurés par nous** : parmi les domaines « autres », des domaines d'entreprise reconnaissables (bloomberg.net 21 commits, spendesk.com 14, igalia.com 10, audiocodes.com 3, google.com 3, ibm.com 3, et d'autres à 1) ; un domaine n'est pas un employeur. Scorecard `Contributors` 10 : « 115 contributing companies or organizations » (heuristique de Scorecard, non vérifiée) | cache `commits/` ; `scorecard.json` |
| processus de sécurité | **tenu** : SECURITY.md (38 377 octets) : accusé de réception « within 5 days », réponse détaillée « within 10 days », programme HackerOne cité, modèle de menace ; releases marquées `security` dans `index.json` sur 12 mois : 5 (ligne 26), 7 (24), 7 (22) | `security.json`, `index.json` (cache) |
| releases signées avec provenance | **signature vérifiée** : `SHASUMS256.txt.asc` des trois lignes signés par la **même clé personnelle d'un publieur** (`5BE8A3F6…B168D356`, `VALIDSIG` sans statut d'expiration ni de révocation), citée par `nodejs/release-keys` et par le README au tag, parmi **8 clés principales de publieurs** (20 autres clés pour d'anciennes releases, dans un bloc à part). Ces deux sources sont sur GitHub, indépendantes de nodejs.org mais pas de GitHub. **Aucune provenance** dans le dossier de la version ; ailleurs, non cherchée | P4 et P6 de N1 ; README au tag (cache) |
| délai de correction des CVE | **non mesuré** (5 à 7 releases `security` par ligne sur 12 mois : un compte, pas un délai) | `index.json` |
| CLA et éditeur unique | **pas de CLA** : CONTRIBUTING au tag cite le « Certificate of Origin » (2 lignes), « CLA » 0 ; README : « OpenJS Foundation provides support for the project » (projet soutenu par une fondation) | P9 de N1 ; README au tag (cache) |
| Scorecard ≥ 6 | **tenu, au seuil** : 6 (analyse du 2026-12-10T22:19:21Z, Scorecard v5.7.0). Contrôles : Maintained 10, Security-Policy 10, Contributors 10, Fuzzing 10, CI-Tests 10, Dangerous-Workflow 10, Dependency-Update-Tool 10, License 9, Pinned-Dependencies 8, SAST 7, Code-Review 5, CII-Best-Practices 5, Branch-Protection 1, Binary-Artifacts 0, Token-Permissions 0, **Vulnerabilities 0** (« 135 existing vulnerabilities detected » ; détail lu en comptes : 135 liens vers osv.dev, préfixes GHSA 70, CVE 22, PYSEC 22, RUSTSEC 21 ; PYSEC et RUSTSEC désignent des écosystèmes Python et Rust, donc des dépendances du dépôt ; ce qui en est embarqué dans le binaire `node` n'est pas lu), Signed-Releases -1, Packaging -1 | `scorecard.json` (cache) |
| maturité | ligne 26 en LTS depuis le 2026-10-28, fin déclarée 2029-04-30 ; pas de 0.x | `schedule.json` (cache) |

## Règle « Risqué »

| Cas (doc 04, §1) | Au 10/12/2026 |
|---|---|
| Aucune release depuis plus de 12 mois | non (3 jours) |
| Projet archivé | non |
| Mainteneur unique sans soutien | non (154 comptes, soutien d'une fondation) |
| Compromission non résolue | non recherchée |

Aucun cas « Risqué » n'est réalisé.

## Lecture selon la règle

Un critère n'est pas rempli : **aucune provenance vérifiée** (absente du dossier de la version, non cherchée ailleurs ; signature seule). Deux sont non mesurés : le **délai des CVE** et les **employeurs** (Scorecard en donne une estimation). La règle dit : « un critère manque » → À surveiller ; un critère non rempli donne la même lecture.

Précédents du doc 04 :
- **Go amont** (ligne 149) : même critère manquant (signature sans provenance), plus un CLA avec un éditeur unique ; décision du propriétaire « À surveiller » le 26/11.
- **Loki** (ligne 131, « Sain, mais un seul éditeur ») : sans signature ni attestation, et pourtant « Sain ».

Ce qui distingue Node.js de Go amont : pas de CLA, soutien d'une fondation au lieu d'un éditeur unique. Ce qui pèse contre lui : Scorecard exactement au seuil, `Vulnerabilities` à 0 avec un compte non lu, et une clé **personnelle** d'un publieur, et non une clé de projet.

## Plan de sortie (écrit avant la question ; exigé si « À surveiller » au chemin critique)

| Sortie | État |
|---|---|
| Retirer la cible Ubuntu 24.04 de la matrice | toujours disponible ; c'est déjà la sortie écrite pour mmdebstrap 1.4.3 (additif de la ligne 211) et pour noble (additif de la ligne 227). Node amont ne sert qu'à cette cible : rien d'autre n'en dépend |
| Changer de ligne LTS (24 ou 22) | ne couvre qu'un défaut propre à une ligne (par exemple la glibc, mesurée en N3) ; même projet, mêmes clés : **pas une sortie** pour un défaut du projet |
| nodejs de noble | interdit (« Risqué », additif de la ligne 155) : **pas une sortie** |
| Construire `web/dist` sans Node | **non évalué** (remarque du [cadrage](u24-node-cadrage.md), non proposée) |

Aucune de ces sorties n'est **mesurée**. Seule la première est disponible sans travail neuf.

## Options

| Option | Effet |
|---|---|
| À surveiller, chemin critique | Lecture à la lettre (aucune provenance vérifiée) et cohérente avec Go amont. Plan de sortie ci-dessus, inscrit au §6. N3 peut être préparé |
| Sain | Demande une justification écrite (« ou presque, avec justification ») : précédent de Loki, pas de CLA, soutien d'une fondation. Mais Go amont, au même critère non rempli, est « À surveiller » ; Scorecard au seuil et `Vulnerabilities` non lu. Pas de plan de sortie exigé. N3 peut être préparé |
| Risqué | Aucun cas de la règle n'est réalisé ; il faudrait une décision hors règle. La cible Ubuntu 24.04 n'aurait plus de sortie que son retrait |

**Recommandation : À surveiller, chemin critique.** La règle le dit (un critère non rempli : aucune provenance vérifiée), et Go amont, au même critère, a reçu ce verdict ; « Sain » demanderait une justification que Scorecard au seuil et le compte de `Vulnerabilities` non lu affaiblissent.

**Second envoi**, après la réponse (sauf « Risqué ») : le choix de la ligne (26, 24 ou 22 ; v26.15.0 retenue par le critère du cadrage). Il dira que la compatibilité avec la glibc de noble n'est mesurée qu'en N3, et quel repli suit un échec.

## Inscription prévue

En **additif**, sans ligne insérée (règle consignée le 07/12), avec la date et l'heure de la réponse :

| Réponse | Emplacement au doc 04 |
|---|---|
| À surveiller | additif à la ligne 149 (Go amont, « À surveiller, chemin critique ») pour le verdict ; additif à la ligne 226 (plan de sortie de Go amont) pour le plan de sortie ; ligne « Node.js (amont) » ajoutée à `tools/health/projects.tsv` (dépôt `nodejs/node`, chemin critique), comme Go (ligne 92) |
| Sain | additif à la ligne 130 (« Sain »), avec la justification écrite ; même ligne dans `projects.tsv` |
| Risqué | additif à la ligne 155 (« Risqué → interdit ») ; cible Ubuntu 24.04 à revoir (retrait) |

Le tableau Scorecard du §2 n'est pas touché (insertion de ligne) : le relevé est cité dans l'additif.

## Erratum de N1

P8 du [résultat de N1](u24-node-n1-predictions.md) donne la fenêtre des 1 000 commits « du 2026-10-04 (02:47:38Z) au 2026-12-10 » : 02:47:38Z est la date d'**auteur** du dernier commit de la page 10 ; sa date de **committer**, celle que filtre `since`, est 2026-10-15T13:26:51Z (relu au cache le 10/12, après la relecture du conseiller). La fenêtre réelle est donc de 56 jours. Le compte et les classes de P8 ne changent pas.

## Statut

**Répondue** : « À surveiller (Reco.) », verbatim, réponse reçue à 2026-12-11T08:26:26Z (question posée à 2026-12-10T23:46:20Z). Inscrit au doc 04 en additif aux lignes 149 (verdict) et 226 (plan de sortie) à 2026-12-11T08:26:48Z, et ligne « Node.js (amont) » ajoutée à `tools/health/projects.tsv`. Suite : second envoi, le choix de la ligne.

## Relectures

- Relecture du conseiller faite **après** le commit `900240ce`, avant la question. Retouches faites ensuite : fenêtre des commits relue sur les dates de committer (erratum de N1) ; « aucune provenance vérifiée » au lieu de « manque » ; portée (binaire `node`, npm et corepack en N3) ; détail de `Vulnerabilities` lu en comptes ; « soutenu par une fondation » ; statut.
- **Ces retouches ne sont pas relues** par le conseiller.
