# Brique 07d, préparation de la clôture à sec : prédictions et résultats

Ouvert à 2026-11-30T22:46:19Z (heure lue par `date -u`). Tranche commencée au message « continue » (relu à 22:43:20Z). Rien n'est
clos : la clôture est un choix du propriétaire. Avis du conseiller avant l'écriture : deux éléments du seuil ne sont pas encore
prouvés pour `17cc214b`, « 0 stdlib » (aucune mesure archivée ne le dit en clair) et « scanné par le CronJob » (seuls des Jobs
manuels l'ont scanné).

## Mesure 1 : entrées du scan du deb par paquet (`cloture-stdlib.sh`)

Lecture seule par l'auditeur dans Grafana (Loki, lignes d'`entrees-scan`, cible portée sur `17cc214b` en R8d). Rien écrit. Aucun
accord demandé : même forme que `deb-go-6859.sh` de la 07c et `entrees-scan-4-verif.log` (R8e).

| Cas | Prédiction | Confiance |
|---|---|---|
| C1 | 2 scans du deb datés du 30/11 à partir de 20:00Z : R8a puis R9h (`dc00b45b`) | Moyenne (le scan de R8a n'est vu que si `entrees-scan` l'a lu après R8d ; R8e a compté 5 lignes pour le scan « scanne 1796069452 », soit 2026-11-30T20:10:52Z) |
| C2 | 5 entrées dans le dernier scan (une ligne par entrée et par scan, comme en R8e) | Haute |
| C3 | 0 entrée sur un paquet `stdlib` | Haute (go1.26.11 amont ; base Grype sans entrée pour 1.26.11, relevé de la 07c) |
| C4 | 0 entrée `GO-2026-6859` | Haute |
| C5 | 5 entrées sur `go-chi/chi` (les 5 identifiants du VEX `5639b111`) | Haute |
| C6 | 0 entrée KEV | Haute |

Échec du script (réponse vide, champ `package` absent) : rien n'est réécrit ; le journal est renommé `-1` et la cause consignée.

### Passage -1 (lancé à 2026-11-30T22:46:44Z, journal [`cloture-stdlib-1.log`](cloture-stdlib-1.log)) : 5 OK, 1 KO

C1, C3, C4, C5 et C6 conformes : 3 scans du deb sur 24 h (11:17:24Z, 20:10:52Z, 20:32:55Z), le dernier à **0 entrée stdlib, 0 `GO-2026-6859`, 5 entrées sur `pkg:golang/github.com/go-chi/chi@v5.2.3`, 0 KEV**. **C2 à 6 au lieu de 5** : la seconde requête ne filtrait pas `id`, et une ligne sans aucune des trois étiquettes (`{}`, compte 1) s'y ajoute. Défaut du script, pas de la mesure : sa nature n'est pas mesurée (R8e compte à part un document VEX par scan, piste probable, non vérifiée).

Correction (note de 2026-11-30T22:47:02Z) : filtre `id=~".+"` ajouté à la seconde requête, comme à la première ; prédictions C1 à C6 inchangées ; passage 2 lancé après le commit de la correction.

### Passage 2 (lancé à 2026-11-30T22:47:07Z, en-tête du journal, journal [`cloture-stdlib.log`](cloture-stdlib.log), script corrigé) : 6 cas, 0 écart

**C1 à C6 conformes.** Dernier scan du deb (2026-11-30T20:32:55Z, celui de R9h, referrer `dc00b45b` de `17cc214b`) : 5 entrées,
toutes sur `pkg:golang/github.com/go-chi/chi@v5.2.3`, **0 entrée stdlib**, 0 `GO-2026-6859`, 0 KEV. L'élément « sans entrée
`stdlib@1.24.4` » du seuil est mesuré sur le deb en service.

## Bilan de clôture à sec (note de 2026-11-30T22:47:41Z), rien clos

### Seuil (réécrit le 26/11 à 15:55:55Z), élément par élément, sur le deb en service `17cc214b`

| Élément | Mesure archivée | État |
|---|---|---|
| Compilé par Go amont go1.26.11, archive vérifiée par sha256 et `.asc` | [`asc-cle.log`](asc-cle.log), [`asc-emetteur.log`](asc-emetteur.log) (26/11) ; archive `entrees/builders/go@2dfbca42` | tenu |
| Dans la racine de sbuild de l'image de builder construite par la pipeline de la plateforme | [`pipeline-go-provenance.log`](pipeline-go-provenance.log) (`627a3614`, archive Go dans `resolvedDependencies`) ; racine refaite dans le domaine égale à la couche de `627a3614` ([`e9-racine.log`](e9-racine.log)) | tenu |
| Signé par Chains | [`construction-go-4-provenance.log`](construction-go-4-provenance.log) (R6a) | tenu |
| Signé en OpenPGP (09) | [`openpgp-go-4-signer.log`](openpgp-go-4-signer.log), [`signes-go-4-verifier.log`](signes-go-4-verifier.log) (R7) | tenu |
| Admis par la porte | [`porte-go-4-juger.log`](porte-go-4-juger.log) (R6b), rejouée après la VSA : [`porte-go-9-juger.log`](porte-go-9-juger.log) (6/6 enveloppes, VSA et scan `ok`) | tenu |
| Scanné par le CronJob `scan/scan-sample-app-deb` | [`scan-go-4-cible.log`](scan-go-4-cible.log) (R8a) et [`vex-go-4-apres-scan.log`](vex-go-4-apres-scan.log) (R9h) : **Jobs manuels** créés depuis le CronJob | **réserve** : aucun passage planifié sur `17cc214b` à cette heure |
| Sans entrée `stdlib@1.24.4` | [`cloture-stdlib.log`](cloture-stdlib.log) : 0 stdlib, 5 chi | tenu |

Au-delà du seuil : VEX chi `5639b111` (5 écartées), KPI relevés (pins 2 → 0), **VSA `PASSED` du domaine de rejeu** (`5bca79d7`).

### Réserves, reconstruites depuis le README, `revision-4-predictions.md` et `e9-predictions.md`

**Levées** (avec journal) :
- porte non rejouée sur la provenance du rattrapage (README, 26/11) : `porte-go-9-juger.log` couvre 6/6 enveloppes, `c8945ca4` comprise ;
- deb en service sans VEX entre R8 et R9 : levée par R9 (`5639b111`) ;
- `deb-go.sh` (`PKGGO`) et `paquets.sh` (`CR3`) sur la 1.0.0-3 : levée par R2 (`stdlib_amont4`) ;
- « 0 stdlib » non montré en clair : `cloture-stdlib.log`.

**Couplées, un seul choix** (renvoyées « à la clôture » par le README, l. 370, 470 et 523) :
- `poc/packaging/debian` et `verrou-deb.txt` restent en 1.0.0-2 (décision « Variante dans la 07d ») : deux copies de `debian/` ;
- liste revue : `construire-builder@746c2e11` et `construire-deb@3726ff0b` de la 06 gardées ; commentaire de `taches.yml` (l. 110) ;
- rejeu de zéro (`rejeu-entrees.sh`, `s4d.sh`, `s4d3.sh`, `s6a.sh`, `s6b.sh`) resté sur l'ancienne chaîne : il reconstruirait
  `ed471138` et le deb `60f25f5c`, exposé à `GO-2026-6859`, et y remettrait scan, fraîcheur et VSA ; jamais rejoué ;
- `g7-etat.sh` (07a) faux (cible `60f25f5c`), sans appelant.
Retirer les deux références sans bascule ferait refuser par la porte ce que le rejeu de zéro produit. Prix de « bascule d'abord » :
**non mesuré** ; repère, la 07c a porté ses scripts du rejeu à sec en au plus 1 h 14 min 00 s pour une image seule, et la chaîne deb
ajoute l'image de builder, l'entrée Go et la fermeture. Le travail resterait à sec, sans rejeu de zéro joué.

**Gardées** :
- scan planifié de `17cc214b` : premier passage le 2026-12-01 à 11:15Z (horaire `15 11 * * *` Etc/UTC, [relevé de la 06](../../06-deb-sbuild/resultats/lecture-u13-apres.log) ; dernier passage planifié vu dans Loki : 2026-11-30T11:17:24Z, sur `734e2abd`) ; un relevé en lecture des Jobs du CronJob,
  comme celui de la 07c, la lèvera ensuite ;
- écart de la section 4 bis de la politique figée (`rejeu-go-4.sh` absent de `verifier.version`), gardé le 30/11 (« garde l'écart ») ;
- VEX : `5639b111` du deb en service échoit le 2026-12-30T20:26:48Z ; `575fe339` de `734e2abd` (2026-12-27) et celui de `60f25f5c`
  restent dans Zot ;
- `ed471138` daté du 26/11 avec réserve dans le relevé des KPI (e16) ;
- trace du compilateur à deux sauts ; `porte.rego` ne lit pas la provenance de l'image de builder (décision C) ;
- plan de sortie de Go amont non mesuré (doc 04, « À surveiller, chemin critique ») ;
- OpenPGP : la porte ne juge pas l'attestation de lien, jetons d'horodatage non vérifiés, `essai_attest` non rejoué ; rpm, dépôt rpm
  et ancien deb absents de `signes/**`, deb 1.0.0-3 resté dans `signes/**` ;
- traces absentes de Loki : pose de la ConfigMap `porte`, `kubectl replace` du CronJob, suspension et reprise, gabarit des
  déclencheurs, création de la clé Transit `lien` (audit de l'API et d'OpenBao non collectés) ;
- chemin du webhook des déclencheurs non exercé (rattrapage seul) ;
- premier `sbuild` de R6a en 2 197 s, cause non mesurée (305 s au second) ;
- 13a : liste fermée, `math/log.go` sous `BSD-3-Clause` ;
- rpm (05) compilé avec le Go de Rocky : question ouverte (condition 5), hors de la 07d ;
- domaine de rejeu : go1.26.10 laissé sous `/opt/go1.26.10` (sert à rejouer la VSA) ; `sc-replay` et le réseau
  `supply-chain-replay` démarrés depuis le pas 1 de l'étape 9 (les arrêter est une action sur la VM, à l'accord).

### Effort

9 h 39 min 07 s sur 143 tranches avant cette préparation (somme de la [carte](07d-carte.md)), plus cette tranche. Estimation 16 h,
seuil de décision 32 h : la règle des 2× ne se déclenche pas.

### Décisions à poser au propriétaire (avis du conseiller)

1. « Que faire de la 07d ? » : **« Clore avec réserves »** (recommandé : le seuil ne demande pas la bascule ; bascule, retraits de la
   liste revue, `taches.yml` et `g7-etat.sh` reportés au chantier du rejeu de zéro) ou « Bascule d'abord ».
2. `sc-replay` et son réseau : les arrêter (action sur la VM) ou les laisser démarrés.

### Corrections après relecture du conseiller (note de 2026-11-30T22:50:35Z)

Le bilan ci-dessus reste tel quel ; ces corrections le précisent.
- **Réserve `PKGGO` et `CR3` : gardée, pas levée.** R2 a ajouté des étapes `*_amont4` et laissé figées celles de la 1.0.0-3
  (`revision-4-predictions.md`, l. 281-284). `deb-go.sh` garde `PKGGO=b11c99a9` (l. 42) ; `etape_deb_amont` de la 13a compare le deb
  1.0.0-3 à `CR3`, devenu le copyright de la 1.0.0-4 (l. 243), et sortirait en « ÉCART copyright », ce qui est attendu ;
  `notices-go-amont.sh` a servi une fois (A5). Ces scripts sont figés : ne pas les relancer sans réécrire leurs constantes.
- **Dernier scan du deb** : la requête Loki ne lit ni le sujet ni le referrer. Le recoupement se fait par l'heure : `scannedAt`
  2026-11-30T20:32:55Z tombe dans la fenêtre du Job de R9h (20:27:05Z à 20:33:07Z, [`vex-go-4-apres-scan.log`](vex-go-4-apres-scan.log)),
  qui a publié `dc00b45b` comme referrer de `17cc214b`. La cible d'`entrees-scan` est `17cc214b` depuis R8d.
- **Porte et rattrapage** : `porte-go-9-juger.log` ne nomme pas `c8945ca4`. Il couvre 6/6 enveloppes, contre 4/4 en R6b
  ([`porte-go-4-juger.log`](porte-go-4-juger.log)), jugé avant le rattrapage : les deux de plus sont celles du rattrapage.
- Vérifié : [`asc-cle.log`](asc-cle.log) porte le sha256 `9849f4e0…` de l'archive et `VALIDSIG 0E225917…` (code 0 de `gpgv`).
- Procédure : `f6e72e37` a été commité sans `make reuse` avant ; lancé juste après, il est conforme.

## Après la clôture : arrêt du domaine de rejeu (prédiction écrite à 2026-11-30T22:58:02Z)

Accord nommé « Arrête-les » (message à 2026-11-30T22:57:28Z), sur la question « Que faire de sc-replay et de son réseau ? ».
Étape `arreter` ajoutée à [`rejeu-go-releve.sh`](../rejeu-go-releve.sh) (journal `e9-arreter.log`, refusé s'il existe) : `virsh
shutdown`, attente de 120 s au plus, **aucun `destroy` de repli**, puis `net-destroy` du réseau si la VM est arrêtée.

| Cas | Prédiction | Confiance |
|---|---|---|
| A1 | avant : réseau `supply-chain-replay` actif, `sc-replay` `running`, autostart `disable` | Haute |
| A2 | `sc-replay` arrêtée en moins de 120 s (démarrage relevé à 12 s ; Debian répond à l'ACPI) | Haute |
| A3 | après : réseau inactif, `sc-replay` `shut off`, autostart `disable` | Haute |
| A4 | VM du PoC après : `sc-confiance=2 sc-build=3 sc-stockage=4` (identifiants inchangés, comme avant le pas 1) | Haute |

Si A2 tombe : KO, réseau laissé actif, rien forcé ; la suite revient au propriétaire.

### Arrêt : résultat (écrit à 2026-11-30T22:58:19Z), journal [`e9-arreter.log`](e9-arreter.log)

**A1 à A4 conformes, 0 écart.** Lancé à 22:58:07Z, fini à 22:58:10Z : `sc-replay` arrêtée 2 s après la demande, sans `destroy` ;
réseau `supply-chain-replay` inactif ; autostart `disable` ; VM du PoC après : `sc-confiance=2 sc-build=3 sc-stockage=4`. La réserve
« `sc-replay` et son réseau encore démarrés » de la clôture est levée ; go1.26.10 reste sur le disque de la VM, sous `/opt`.
