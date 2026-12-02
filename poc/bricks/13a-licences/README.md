# Brique 13a : licences déclarées, REUSE et bundle de sources (partie locale)

Seuil (README, brique 13a) : 0 `NOASSERTION` ; 100 % d'expressions SPDX valides ; 0 violation ERROR ; bundle de sources GPL en referrer.

## Chaîne

1. **Extraction complète de la fermeture, sans réseau** : `go mod download` avec la fermeture Hermeto servie en `GOPROXY`. Il faut toute la fermeture, pas seulement les modules du build : une dépendance propre à Windows comme `mousetrap` n'est extraite que de cette façon, et sans elle sa licence reste inconnue.
2. **SBOM Syft avec licences**, sans réseau : cache de modules Go (`SYFT_GOLANG_SEARCH_LOCAL_MOD_CACHE_LICENSES`) et lockfiles npm.
3. **Verdict** : [`licences.py`](licences.py) avec la [politique](policy.json) et la liste SPDX 3.27.0 (paquet `spdx-license-list-data` du nixpkgs épinglé).
   - Expression retenue : une **curation revue** si elle existe (clé PURL normalisée, partagée avec la brique 07a), sinon les licences déclarées combinées par AND.
   - Validation des identifiants et des exceptions SPDX ; les `LicenseRef-` ne passent que s'ils sont autorisés.
   - Classement allow / warn / deny : OR retient la branche la plus favorable, AND la plus défavorable.
   - **ERROR** pour NOASSERTION, une expression invalide ou une licence absente de la politique.
4. **Obligations de sources** (GPL, LGPL, MPL…) : le fichier source de la dépendance (zip de module Go, archive npm) doit être dans la fermeture, sinon ERROR. Les fichiers trouvés sont attachés à l'artefact en **referrer** `application/vnd.supply-chain.source-bundle.v1` (annotation `retention=P10Y`).
5. **REUSE** sur nos dépôts : le dépôt et `poc/sample-app` portent chacun un `REUSE.toml` (Apache-2.0) et le texte de la licence.

La sortie est le prédicat `https://supply-chain.example/licences/v1`. La porte du banc C le lit (`violations.error`) et refuse dès qu'il y a une erreur (cas `c8-licence`).

La politique fournie vise une **application distribuée en binaire sous licence permissive** : la GPL y est refusée. Les paquets rpm/deb de logiciels GPL relèveront d'une autre politique, avec obligations de sources mais sans refus.

## Résultats ([`bench.sh`](bench.sh), journal : [`resultats/bench.log`](resultats/bench.log))

| Cas | Résultat |
|---|---|
| **oras v1.3.6** (23 modules Go) | **0 ERROR, 0 NOASSERTION, 0 invalide**, 4 avertissements |
| Négatif : même SBOM sans recherche de licences | 23 NOASSERTION → **refusé** |
| **sample-app** (Go + npm) | **0 ERROR, 0 NOASSERTION, 0 invalide** |
| GPL-3.0-or-later | ERROR (deny) |
| `MIT AND (Apache-2.0` | ERROR (expression invalide) |
| Composant sans licence + curation revue | OK (curation appliquée) |
| LGPL-2.1-only, source présente dans la fermeture | Avertissement ; **source attachée en referrer** à l'image (rétention P10Y) |
| LGPL-2.1-only, source absente | ERROR (obligation impossible à tenir) |
| REUSE sur sample-app | **Conforme** (REUSE 3.3, 10 fichiers sur 10) |
| REUSE sur le dépôt entier | **Conforme** (REUSE 3.3, 76 fichiers sur 76) |
| Négatif REUSE : fichier sous GPL-3.0-only sans texte de licence | **Non conforme** (« Missing licenses: GPL-3.0-only ») |

Tests unitaires ([`test_licences.py`](test_licences.py)) : 9 tests réussis. Ils couvrent la grammaire SPDX et la normalisation, les expressions invalides, NOASSERTION et curation, les PURL écrits autrement, OR et AND, les licences hors politique, les `LicenseRef`, les entrées non SPDX, les exclusions et les obligations de sources.

## Rejeu sur le laptop (29/10/2026)

Journal : [`resultats/bench-laptop.log`](resultats/bench-laptop.log). **Sortie identique au cloud** (7 contrôles sur 7), à un détail près : le digest de l'image de test régénérée à chaque passage.

**Constat : le SBOM de Syft dépend de l'hôte.** Le premier passage a trouvé 4 composants pour sample-app, dont un `NOASSERTION` (ERROR), contre 3 dans le cloud. Quand un `go` est dans le `PATH`, Syft 1.38 analyse les sources (métadonnées `go-source-entry`) et ajoute le **module principal** `example.com/supply-chain/sample-app`, sans version ni licence. Sans `go` dans le `PATH`, il ne l'ajoute pas. Ni le cache de modules ni le réseau n'y sont pour rien (vérifié avec un cache vide et sans réseau). Correctif du banc : Syft est lancé avec un `PATH` réduit à son seul dossier. Sur la plateforme, la tâche de scan tournera dans une image épinglée par digest, sans toolchain. La licence du module principal (le produit lui-même) relève de REUSE, pas du SBOM des dépendances.

## Constats

- **Les 4 avertissements d'oras ne sont pas cosmétiques.** Trois viennent de fichiers de licence que Syft ne reconnaît pas (empreinte au lieu d'un identifiant). Pour `go.yaml.in/yaml/v4`, le fichier ignoré contient probablement la part MIT d'une licence double, que la déclaration « Apache-2.0 » omet. C'est le rôle de **ScanCode** (brique 13b) de trancher ces cas.
- `opencontainers/go-digest` est sous **Apache-2.0 AND CC-BY-SA-4.0** (licence de la documentation) : avertissement à faire valider par le référent juridique.
- La **curation** reste le dernier recours. Elle est versionnée (dépôt `ort-config`), porte une preuve (fichier LICENSE vérifié, hash `go.sum`) et passe par une revue.
- Le **dépôt `supply-chain`** est sous **Apache-2.0** (décision du propriétaire du 28/10/2026) et conforme REUSE 3.3 : `REUSE.toml` à la racine, texte dans `LICENSES/`, contrôle par `make reuse`.

## Reproduction

```bash
B03=<WORKDIR du banc 03> SPDX=<spdx-license-list-data>/json REG=localhost:5000 WORKDIR=/tmp/b13 ./bench.sh
```

Outils : Syft, reuse, Go ≥ 1.26.7, oras, crane. Aucun accès réseau.

## Reste à faire

- **Laptop** : tâche Tekton de confiance, prédicat signé par une clé dédiée ; rpm/deb : licences des métadonnées de distro normalisées en SPDX (`fedora-license-data`, DEP-5) et bundle SRPM ou `.dsc` en referrer (briques 05, 06 et 09).
- **2c** : ORT + ScanCode pour les licences « concluded » et la précision mesurée avec un référent juridique (brique 13b).

## Volet rpm/deb, ouvert le 12/11/2026 (« Oui, ouvre-le », reçu après le `date -u` de 19:34:52 UTC)

Premier pas préparé à sec, **NON LANCÉ** (accord nommé attendu) : étape `deb` de [`paquets.sh`](paquets.sh), sur l'hôte, sans réseau, ni
cluster, ni Zot, ni VM. Le deb de S3 de la 06 (sha256 épinglé) est lu par [`paquets.py`](paquets.py) sans rien extraire ni exécuter ; son
copyright DEP-5 devient un SBOM CycloneDX jugé par `licences.py`, avec la même politique ; quatre témoins négatifs doivent être refusés.
Banc hors réseau : neuf cas au code attendu ([journal](resultats/paquets-essai-local.log)). Protocole, prédictions P1 à P5 et limites :
[`resultats/paquets-predictions.md`](resultats/paquets-predictions.md). Le rpm (après S1 de la 05), le `.dsc` et le SRPM en referrer
(après S5b) et la tâche signée suivent.

**Premier passage de `deb`, le 12/11/2026 de 19:43:12 à 19:43:13 UTC (« Oui, lance deb »)** : code 0, P1 à P5 tenues ([journal](resultats/paquets-deb.log),
[résultats](resultats/paquets-predictions.md)). Licence déclarée du deb de la 06 : `Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)`, 0 erreur,
0 NOASSERTION, 0 invalide ; copyright du deb identique à celui du dépôt ; quatre témoins refusés au motif attendu.

**Étape `modules` ajoutée à sec, NON LANCÉE** (après « continue ») : rapproche les dépendances compilées dans le binaire Go du deb (informations
de build lues en mémoire, binaire jamais exécuté) des paragraphes `Files` du copyright ; bibliothèque standard de Go en écart ; témoin
sans le paragraphe de `chi`. Banc hors réseau tenu, lecture identique à `go version -m` ([journal](resultats/paquets-modules-essai-local.log)).
Prédictions M1 à M7 : [`resultats/paquets-predictions.md`](resultats/paquets-predictions.md).

**Passage de `modules`, le 12/11/2026 de 19:53:09 à 19:53:11 UTC (« Oui, lance modules »)** : code 0, M1 à M7 tenues ([journal](resultats/paquets-modules.log),
[résultats](resultats/paquets-predictions.md)). Binaire compilé avec go1.24.4 ; seule dépendance, `chi` v5.2.3, couverte par son paragraphe MIT ;
témoin refusé. Écart ouvert, à décider : la bibliothèque standard de Go est compilée sans être déclarée dans le paquet (`Built-Using` absent).

**Étape `stdlib` ajoutée à sec, NON LANCÉE** (décision « Axe 3, puis 1+2 ») : la bibliothèque standard de Go devient un second composant du
prédicat de licences, avec la licence que Debian déclare pour `golang-1.24-src` 1.24.4-1 (paquet de la fermeture de S3 de la 06, sha256 épinglé,
recoupé avec le verrou et le buildinfo) ; le deb n'est pas modifié. Banc hors réseau tenu ([journal](resultats/paquets-stdlib-essai-local.log)).
Prédictions S1 à S6 : [`resultats/paquets-predictions.md`](resultats/paquets-predictions.md). Axes 1 et 2 (`Static-Built-Using`, notice de Go
dans le paquet) : une seule révision du paquet, après S5b.

**Passage de `stdlib`, le 12/11/2026 à 20:05:09 UTC (« Oui, lance stdlib »)** : code 1, `bilan : KO`, comme prédit (S1 à S4 et S6 tenues, S5 en partie)
([journal](resultats/paquets-stdlib.log), [résultats](resultats/paquets-predictions.md)). Le copyright de Debian pour `golang-1.24-src` nomme la licence du
projet « Go », hors SPDX, avec quatre autres noms hors SPDX et `X11` hors politique : la bibliothèque standard n'est pas déclarable telle quelle. Suite à
décider ; le deb n'est pas modifié.

**Traduction du nom « Go » préparée à sec, NON APPLIQUÉE** (« Oui, prépare-la ») : [`traductions-dep5.json`](traductions-dep5.json), traduction par nom
dans `paquets.py` (pas une curation de `licences.py`, qui remplacerait toute l'expression), liée au sha256 du texte de la licence et appliquée seulement
après revue du propriétaire. Le texte « Go » de Debian est celui de `BSD-3-Clause` plus une concession de brevets de Google, qui resterait hors de
l'expression ([détail](resultats/paquets-predictions.md)).

**Relance de `stdlib`, le 12/11/2026 à 20:13:36 UTC (« Oui, relance stdlib »)** : code 1, T1 à T3 tenues ([journal](resultats/paquets-stdlib.log), premier passage
[conservé](resultats/paquets-stdlib-premier-passage.log)). « Go » traduit en `BSD-3-Clause` après revue ; restent quatre noms hors SPDX (`FreeBSD`, `MPEG`,
`noderivs`, `BSD-3-clause-svgpan`) et `X11` hors politique. Suite à décider.

**Étape `noms` ajoutée à sec, NON LANCÉE** (étude, « Oui, prépare-la ») : pour les cinq noms restants, dit si leurs paragraphes portent sur du code lié
dans `sample-app` (noms de fonctions qualifiés cherchés dans le binaire ; `cmd`, `testdata` et `debian` classés par les règles de `go build`) et compare
leurs textes aux textes SPDX candidats ; aucun verdict. Banc hors réseau tenu ([journal](resultats/paquets-noms-essai-local.log)) ; prédictions N1 à N6
([détail](resultats/paquets-predictions.md)).

**Passage de `noms`, le 12/11/2026 de 20:23:00 à 20:23:02 UTC (« Oui, lance noms »)** : code 0 ([journal](resultats/paquets-noms.log), [résultats](resultats/paquets-predictions.md)).
`FreeBSD`, `MPEG`, `noderivs` et `BSD-3-clause-svgpan` ne portent sur aucun code lié ; **`X11` si** : son paragraphe couvre aussi des fichiers de `src/runtime/`
(N5 non tenue), et son texte est, en mots normalisés, celui de `MIT` (0,979), pas celui de `X11` de SPDX (0,837). Décisions possibles : traduction revue
`X11` -> `MIT`, règle qui écarte les paragraphes non liés.

**Traduction `X11` -> `MIT` préparée, NON APPLIQUÉE** (« Oui, prépare-les ») : seconde entrée de [`traductions-dep5.json`](traductions-dep5.json), liée au texte
(`75fce626…`), en attente de revue. La règle qui écarterait les paragraphes non liés n'est pas préparée ce soir.

*Additif du 12/11/2026* : traduction `X11` -> `MIT` revue par le propriétaire (« Oui, je valide », inscrite à 20:33:23 UTC). **Étape `lies`
préparée à sec, NON LANCÉE** : `stdlib` avec la règle des paragraphes non liés (`paquets.py --lies`) ; un paragraphe n'est écarté que si
chacun de ses motifs est probant contre (empaquetage, cmd, testdata, paquet absent du binaire dont la source a une fonction à corps) ;
lecture du binaire par le projet, pas une règle de Debian. Banc hors réseau : 8 cas, 8 OK ; autres bancs inchangés. Prédictions L1 à L5
dans [`resultats/paquets-predictions.md`](resultats/paquets-predictions.md) (10 paragraphes écartés sur 14, expression `BSD-3-Clause AND MIT AND
BSD-3-Clause AND BSD-3-Clause`). Lancement sur accord nommé, après `vsa`.

**Passage de `lies`, le 12/11/2026 de 21:21:38 à 21:21:42 UTC (« Oui, lance lies »)** : code 0, L1 à L5 tenues ([journal](resultats/paquets-lies.log),
[résultats](resultats/paquets-predictions.md)). 10 paragraphes sur 14 écartés (dont `FreeBSD` et `MPEG`, absence probante de `debug/elf` et `image/jpeg`) ;
bibliothèque standard déclarée `BSD-3-Clause AND MIT AND BSD-3-Clause AND BSD-3-Clause`, deux composants conformes. Restent au propriétaire : expression
filtrée sous le purl du paquet entier sans marque dans le prédicat ; `X11` gardé par des fichiers d'autres architectures.

*Note du 14/11/2026, 21:24:55 UTC (rien n'est réécrit)* : le point « `X11` gardé par des fichiers d'autres architectures » ci-dessus est
**inexact** pour un motif sur neuf. Mesure hors réseau ([script](resultats/x11-fichiers.sh), [journal](resultats/x11-fichiers.log) ;
banc lancé le 14/11/2026 de 21:24:32 à 21:24:33 UTC (`chrono.tsv`), code 0, sur « Oui, dépose-la » à « Je dépose la note X11 de la 13a ? » ; décision « Après S5b » du 12/11/2026 (21:56:54 UTC)) : dans la table des lignes du binaire `sample-app` (deb 0b489d43, binaire `10d475d0…`, égal à la ligne 6 de
[`paquets-modules.log`](resultats/paquets-modules.log), `-trimpath`), `runtime/memmove_amd64.s` est **présent** ; les huit autres motifs
du paragraphe (`memclr_arm.s`, `memmove_386.s`, `memmove_arm.s`, `memmove_plan9_386.s`, `memmove_plan9_amd64.s`, `vlop_386.s`,
`vlop_arm.s`, `vlrt.go`) sont absents ; témoins : `runtime/asm_amd64.s` présent, `runtime/asm_arm.s` absent. `X11` (traduit en `MIT`)
est donc lié par du code linux/amd64 : son maintien par `lies` est juste, l'expression ne change pas, L1 à L5 restent tenues, rien à
relancer. Le point passe de « reste au propriétaire » à « clos par mesure » (à confirmer par le propriétaire). Un critère par fichier
dans `lies` serait une règle nouvelle, non prise. Reste au propriétaire : l'expression filtrée sous le purl du paquet entier sans marque
dans le prédicat.

*Additif du 14/11/2026, 21:29:25 UTC* : **bascule de M5 préparée à sec, NON LANCÉE** (« Oui, prépare-la ») : `paquets.py modules` lit
`Static-Built-Using` (absent : sortie inchangée ; présent : une seule entrée `golang-X.Y (= X.Y.Z-révision)` égale, en version amont,
à la version de Go du binaire, sinon KO). Banc hors réseau [`paquets-m5-essai-local.sh`](resultats/paquets-m5-essai-local.sh) ;
prédictions B1 à B8 dans [`resultats/paquets-predictions.md`](resultats/paquets-predictions.md). Lancements sur accord nommé ; B2 et B3
attendent la révision 1.0.0-2.

*Note du 14/11/2026, 21:32:46 UTC* : banc de la bascule de M5 lancé de 21:32:22 à 21:32:28 UTC (« Oui, lance-le »), code 0, dix `OK`, aucun
`KO` ([journal](resultats/paquets-m5-essai-local.log)) : **B4 à B7 tenues** ; sans le champ, sortie identique à celle d'avant la bascule.
Restent B8 et B1 (accord nommé), B2 et B3 avec la révision 1.0.0-2.

*Note du 14/11/2026, 21:33:54 UTC* : banc de `modules` rejoué avec la bascule (21:33:31 à 21:33:38 UTC, code 0) : **B8 tenue**, journal
identique à celui du 12/11 hors de l'en-tête. Reste B1 sur le vrai deb.

*Note du 14/11/2026, 21:35:00 UTC* : `paquets.sh modules` sur le vrai deb (21:34:42 à 21:34:44 UTC, code 0) : **B1 tenue**, journal
identique hors de l'en-tête et de l'empreinte de `paquets.py`. **Bascule de M5 : B1 et B4 à B8 tenues** ; B2 et B3 avec la révision 1.0.0-2.

*Note du 14/11/2026, 21:40:25 UTC* : règle des 2×, volet rpm/deb : la note X11 et la bascule de M5 (étapes 3 et 4 d'après
S5b) vont de a086e2e (21:19:49 UTC) à 5264a31 (21:35:01 UTC), heures de commit : 0:15:12, soit 0,006 pw. Le recompte hors dépôt
du 13/11 (08:43:32Z) donnait 0,054 à 0,096 pw consommés et 0,10 à 0,20 pw avec la projection des étapes 3, 4 et de la part 13a
de l'étape 5 : la borne haute touche l'estimation du premier pas (~0,2 pw), sous le seuil de 0,4 pw ; aucune décision due.

*Note du 14/11/2026, 22:17:33 UTC* : `paquets.sh deb modules` sur le deb 1.0.0-2 de la 06 (3c6e6a29, 22:16:56 à 22:16:59 UTC, code 0) :
**B2 et B3 tenues, bascule de M5 entièrement tenue (B1 à B8)** ; `Static-Built-Using` (axe 1) et notice de Go en `Comment:` (axe 2)
présents dans le deb ; expression de licence inchangée, 0 erreur.

*Note du 14/11/2026, 22:30:26 UTC* : correction de la note précédente : « code 0 » non mesuré (erreur d'instrument de l'assistant) ; fin
des deux étapes établie par les lignes « fait » de `chrono.tsv`. B2 et B3 restent tenues.

*Note du 14/11/2026, 22:53:08 UTC* : `paquets.sh deb modules` à c279dd2, de 22:52:47 à 22:52:50 UTC, code 0 relevé juste après la commande, sur le deb f66bbeb2 : B2 et B3 tenues de nouveau (deb 1.0.0-2 refait par l'option 1 de la 06).

*Note du 16/11/2026, 21:28:56 UTC* : volet rpm : la normalisation SPDX du tag `BSD and Public Domain` de golang (Rocky 9.7) lui revient, par la décision Q2 du propriétaire (« Oui, reporter ») ; voir [m2-predictions.md](../05-rpm-mock/resultats/m2-predictions.md).

*Note du 16/11/2026, 21:53:30 UTC* : deux points ouverts, non décidés, relevés en portant la notice de Go au spec du rpm (brique 05) et qui touchent aussi le `Comment:` de `debian/copyright` (décision 2 du 12/11) : le texte Go du deb dit « Google Inc. », la `LICENSE` de Go 1.24.7 « Google LLC » ; l'en-tête Sun de `math/log1p.go` porte « provided that this notice is preserved », que la ligne « Based on code © » ne reproduit pas ; voir [m2-predictions.md](../05-rpm-mock/resultats/m2-predictions.md).

*Note du 26/11/2026 (2026-11-26T15:51:20Z), brique 07d* : décision du propriétaire « Sans champ, dérogation », verbatim, sur la question « Que faire de l'axe 1 (Static-Built-Using) ? ». La décision du 12/11 sur l'axe 1 (`Static-Built-Using` tiré de
`golang-1.24-src`) ne vaut plus pour un deb compilé par Go amont : pas de champ, dérogation lintian
`statically-linked-binary` justifiée ; la bascule M5 (« champ absent = sortie inchangée ») ne fait alors plus de contrôle
croisé avec le `.buildinfo` (lu, non mesuré). L'axe 2 (notices en `Comment:`) est rouvert : notices à tirer de l'archive de
Go amont. Rien n'est appliqué tant que la 07d n'a pas sa carte et son estimation. Détail :
[README de la 07d](../07d-deb-go126/README.md).

*Note du 26/11/2026 (2026-11-26T16:10:10Z), brique 07d* : axe 2 pour Go amont : décision du propriétaire « Je valide », verbatim, sur la question « Valides-tu le copyright du correctif (axe 2) ? » ; `Comment:` de `debian/copyright` réécrit pour
go1.26.11 (archive de go.dev), quatre notices gardées (présentes dans les sources de go1.26.11) ; non appliqué.


*Note du 27/11/2026 (2026-11-27T10:26:01Z), brique 07d, étape 8* : étapes `deb_amont`, `modules_amont` et `stdlib_amont` préparées à sec, NON LANCÉES ;
mode `amont` de `paquets.py` (archive officielle de Go, table revue liée à l'archive) ; table
[`traductions-go-amont.json`](traductions-go-amont.json) sans revue ; prédictions A1 à A4 dans
[`resultats/paquets-predictions.md`](resultats/paquets-predictions.md).

*Note du 27/11/2026 (2026-11-27T10:27:40Z), brique 07d, étape 8* : A1 à A4 tenues ([résultats](resultats/paquets-predictions.md)) ; banc 17 cas, 0 écart ;
deb 1.0.0-3 conforme ; `modules` sans `Static-Built-Using` mesuré ; `stdlib_amont` KO voulu (`NOASSERTION`) tant que les trois entrées de
`traductions-go-amont.json` ne sont pas revues par le propriétaire ; le `Comment:` du deb contredit l'archive (constat, rien corrigé).

*Note du 27/11/2026 (2026-11-27T11:44:49Z), brique 07d, révision 1.0.0-4* : décision « Ajouter les deux » (fiat-crypto, SunPro). Forme « bloc » ajoutée
à `paquets.py`, `BSD-1-Clause` et `SunPro` ajoutés à `allow` de `policy.json` (version 2026-11-27), deux entrées dans la table. Banc
`-3` à 21 cas (le `-2` avait raté par ma faute) ; `stdlib_amont` `-3` conforme : `BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro`
([A7, A8](resultats/paquets-predictions.md)).

## Point C1, notice Sun du rpm (02/12/2026, 2026-12-02T08:45:12Z)

Décision du propriétaire « Mesurer, puis reporter », verbatim, sur la question « Que fait-on de la notice Sun du rpm (point C1 de la 13a) ? » (choix proposés : mesurer, puis reporter ; reporter sans mesurer ; corriger le spec maintenant), sur l'avis du conseiller. Mesure hors réseau sur le rpm livré `864d55f4` (M4c, M5b de la 05) et le golang-src 1.25.9 de sa fermeture : U1 à U5 tenues ([prédictions et résultats](resultats/sun-predictions.md), [journal](resultats/sun-fichiers.log), [en-tête](resultats/sun-entete.log)). Sur 15 fichiers de Go à en-tête Sun, **seul `math/log.go` est compilé dans le binaire** (go1.25.9) ; son en-tête exige que la notice soit préservée, et le spec ne la reproduit pas (ligne 89). Le rpm lui-même ne la contient pas non plus (`golang-NOTICES` : « Sun Microsystems » 1, « is preserved » 0, [complément](resultats/sun-notice-rpm.log)) ; ce rpm est celui que le rejeu du 01/12 a reconstruit. **Reporté au volet rpm** : réserve nommée de la 13a, notice SunPro non reproduite pour du code compilé dans le rpm en service (pour le deb 1.0.0-4, SunPro a été ajouté sur « Ajouter les deux »), à corriger à la prochaine Release du rpm avec la notice tirée du golang-src de la fermeture.

## Point C2, expression de Go sans marque (02/12/2026, 2026-12-02T09:59:57Z)

Décision du propriétaire « Reporter », verbatim, sur la question « Que fait-on de l'expression de Go sans marque ? » (point C2 de la 13a) (choix proposés : reporter à la tâche signée, sur l'avis du conseiller ; marquer maintenant). État lu : dans [`paquets-stdlib_amont4.licences.json`](resultats/paquets-stdlib_amont4.licences.json), le composant `pkg:generic/go@1.26.11?checksum=sha256:9849f4e0…` porte `BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro` avec `source: sbom` et `reasons: []` : rien ne dit que l'expression vient d'une liste fermée de 5 entrées (`traductions-go-amont.json`), pas de toute l'archive ; aucun paragraphe écarté sous Go amont (0 « écartée » dans [`paquets-stdlib_amont4.log`](resultats/paquets-stdlib_amont4.log)). Sous le Go de Debian (`lies`, deb de la 06), l'expression était filtrée sous le purl du paquet entier, sans marque non plus. Aucun prédicat `licences/v1` n'est publié par la plateforme ([relevé du 01/12](../20-kpi/resultats/e1-releve-zot-6.log), ligne 342). **Reporté à la tâche signée** : la marque sera conçue avec le schéma du prédicat ; réserve nommée de la 13a. La mesure de C1 (Go 1.25.9) ne lève pas la liste fermée de Go 1.26.11.

## Point C3, X11 sur le Go de Debian (02/12/2026, 2026-12-02T19:31:10Z)

Décision du propriétaire « Confirmer la mesure », verbatim, sur la question « Que fait-on de X11 sur le Go de Debian (point C3 de la 13a) ? » (choix proposés : confirmer la mesure, sur l'avis du conseiller ; sans objet). **Le point « `X11` gardé » est clos par la mesure du 14/11/2026** (note du 14/11 ci-dessus, [journal](resultats/x11-fichiers.log)) : `runtime/memmove_amd64.s` présent dans le binaire du deb 1.0.0-1 (`0b489d43`, Go de Debian 1.24.4), témoins tenus ; le maintien de `X11` (traduit en `MIT`) par `lies` est juste, l'expression ne change pas. Portée : la mesure ne porte pas sur le deb 1.0.0-2 (`f66bbeb2`), non reconstruit au rejeu du 01/12 (replacé comme entrée de l'hôte). Même fait validé sous Go amont (« Je valide les trois », [`paquets-stdlib_amont4.log`](resultats/paquets-stdlib_amont4.log), ligne 35).

## Point C4, tag golang du rpm (02/12/2026, 2026-12-02T19:34:47Z)

Décision du propriétaire « Reporter au volet rpm », verbatim, sur la question « Que fait-on du tag golang du rpm (point C4 de la 13a) ? » (choix proposés : reporter au volet rpm, sur l'avis du conseiller ; mesurer, puis reporter). État lu : le golang-src 1.25.9-1.el9_7 de la fermeture du rpm porte `License: BSD and Public Domain`, hors SPDX ([`verrou-rpm.json`](../../packaging/verrou-rpm.json), ligne 563) ; le rpm de sample-app déclare `Apache-2.0 AND MIT AND BSD-3-Clause` ; aucune étape de la 13a ne lit ce tag. **Reporté au volet rpm** : réserve nommée de la 13a ; le choix entre une table revue et `fedora-license-data` (non audité au doc 04) se fera en écrivant ce volet ; la liaison de `crypto/internal/fips140/aes/aes_generic.go` et de `math/exp_amd64.s` (« public domain », [`m2-predictions.md`](../05-rpm-mock/resultats/m2-predictions.md), lignes 815 à 822) n'est pas mesurée : si elle l'est, le tag `License:` du rpm pourra changer, avec une nouvelle Release.

## Point C5, go-digest sous `CC-BY-SA-4.0` (02/12/2026, 2026-12-02T19:36:03Z)

Décision du propriétaire « Reporter à la 13b », verbatim, sur la question « Que fait-on de go-digest sous CC-BY-SA-4.0 (point C5 de la 13a) ? » (choix proposés : reporter à la 13b, sur l'avis du conseiller ; valider l'avertissement). État lu : `opencontainers/go-digest` (`Apache-2.0 AND CC-BY-SA-4.0`, licence de sa documentation) est un des quatre avertissements du banc oras v1.3.6 (constat de la ligne 48 ci-dessus ; [`bench.log`](resultats/bench.log) ne nomme pas le module) ; sample-app n'est pas concernée (3 composants, 0 avertissement) ; la politique classe `CC-BY-SA-4.0` en avertissement. **Ce même oras 1.3.6 est embarqué dans une image construite par la plateforme**, `plateforme/outils-horodatage@c7bebae2` ([`commun.sh`](../08-trust-plane/commun.sh), ligne 16 ; assemblée par [`tsa.sh`](../08-trust-plane/tsa.sh) depuis la release amont, empreinte et signature GPG vérifiées), image d'outils interne utilisée par les tâches `publier-image` et `preparer-entrees`. **Reporté à la 13b** : avis d'un référent juridique attendu ; réserve nommée de la 13a.

## Clôture (02/12/2026, 2026-12-02T19:47:20Z)

Décision du propriétaire « Clore avec réserves », verbatim, sur la question « Que fait-on de la 13a ? » (choix proposé : clore avec réserves, ou garder ouverte), après les cinq points C (sections ci-dessus). **La 13a est close, seuil tenu sur banc et sur l'hôte, avec réserves** : la plateforme ne produit aucun verdict de licences.

- **Seuil** (0 `NOASSERTION`, 100 % d'expressions SPDX valides, 0 violation ERROR, bundle de sources GPL en referrer) :
  - sur banc le 28/10 (2026-10-28T23:19:57Z), rejoué sur le laptop le 29/10 ([`resultats/bench.log`](resultats/bench.log), [`resultats/bench-laptop.log`](resultats/bench-laptop.log)) : oras v1.3.6 et sample-app à 0 erreur, 0 `NOASSERTION`, 0 invalide ; négatifs refusés (GPL, expression invalide, licences non recherchées, source manquante) ; source du module LGPL de démonstration `example.com/lgpl-demo` attachée en referrer à une image de test du registre du banc, avec `retention=P10Y` ; dépôt et sample-app conformes REUSE ; 9 tests unitaires, repassés le 02/12 sur l'hôte ([journal](resultats/tests-unitaires-2026-12-02.log) : ils ne lisent ni `policy.json` ni `paquets.py`) ;
  - deb 1.0.0-4 de la 07d le 27/11 ([`paquets-deb_amont4.log`](resultats/paquets-deb_amont4.log), [`paquets-modules_amont4.log`](resultats/paquets-modules_amont4.log), [`paquets-stdlib_amont4.log`](resultats/paquets-stdlib_amont4.log)) : copyright DEP-5 et bibliothèque standard de Go amont (`BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro`) à 0 erreur, 0 `NOASSERTION`, 0 invalide ; chaque dépendance compilée a son paragraphe ; témoins refusés ; mesures sur l'hôte ; deb `b87f58bd` scanné sous le même sha256 au rejeu du 01/12 ([`rejeu-go-amont-1-reprise-3.log`](../08-trust-plane/resultats/rejeu-go-amont-1-reprise-3.log), ligne 201).
- **Depuis** : volet deb ouvert le 12/11 ; axes 1 (« Sans champ, dérogation ») et 2 (« Je valide ») pour Go amont ; table de Go amont revue (« Je valide les trois », « Ajouter les deux ») ; points C1 à C5 traités le 02/12 ; la note du 27/11 (« rien corrigé ») et « Reste à faire » sont en partie périmés ([relecture de docs/03](../../../docs/03-validation-briques.md#relecture-des-restes-01122026)).
- **Réserves** :
  - aucune tâche de confiance signée : aucune tâche de la plateforme ne produit `licences/v1` ; 0 prédicat `licences/v1` au relevé anonyme du 01/12, borné aux 31 dépôts `builds/` sur 158 ([relevé](../20-kpi/resultats/e1-releve-zot-6.log), ligne 342) ; licences absentes de Grafana (« source absente » au tableau KPI) ;
  - bundle de sources en referrer mesuré sur une image de test du registre du banc seulement, avec un module LGPL de démonstration, jamais avec une source GPL réelle ni dans le vrai Zot ; `.dsc` et SRPM jamais attachés ;
  - volet rpm absent, aucun rpm jugé ; C1 : notice SunPro non reproduite pour du code compilé dans le rpm `864d55f4` (`math/log.go`) ; C4 : tag `BSD and Public Domain` du golang non normalisé, liaison de deux fichiers « public domain » non mesurée ;
  - C2 : expression de Go tirée d'une liste fermée de 5 entrées sous le purl de toute l'archive, sans marque ; liste fermée contrôlée pour go1.26.11 seulement ;
  - C3 : mesure X11 portée sur le deb 1.0.0-1 seulement ;
  - C5 : go-digest (`CC-BY-SA-4.0`) dans oras 1.3.6, embarqué au moins dans l'image de plateforme `outils-horodatage@c7bebae2`, avis juridique attendu (13b) ; la 13a n'a jugé aucune image d'outils de la plateforme ; les quatre avertissements d'oras restent à trancher par ScanCode (13b) ;
  - étapes de la 13a absentes du rejeu du 01/12 ; constantes de `paquets.sh` (`DEB`, `DEB3`, `DEB4`, `SRC`) figées, à réécrire avant tout relancement ; `policy.json` et `paquets.py` modifiés le 27/11, après le banc du 28/10 (les tests unitaires n'en dépendent pas).
- **Effort : relevé en partie** : 0 h 15 min 12 s pour les étapes 3 et 4 du volet deb (14/11), recompte hors dépôt de 0,054 à 0,096 pw au 13/11 ; étape 8 comptée dans la [carte de la 07d](../07d-deb-go126/resultats/07d-carte.md) (lignes 100 à 102) ; temps du banc et des points C non relevé ; estimation 1 pw au README racine : la règle des 2× ne peut pas être jugée.
