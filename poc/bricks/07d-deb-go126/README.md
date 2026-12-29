# Brique 07d : deb de sample-app compilé en Go 1.26 (trixie-backports)

## État (note de 2026-11-26T13:49:44Z)

**CLOSE le 2026-11-30 (2026-11-30T22:52:38Z), seuil atteint avec réserves** (choix du propriétaire « Clore avec réserves », verbatim (message à 2026-11-30T22:52:11Z), sur la question « Que faire de la 07d ? » (options « Clore avec réserves » et « Bascule d'abord »)). Détail à la section « Clôture », à la fin de ce README. Ce qui suit est l'historique.

**Ouverte le 2026-11-26** (choix du propriétaire « Deb en Go 1.26 », verbatim, sur la question « Quel chantier ensuite ? »). Ce choix ouvre le chantier. Il ne vaut accord nommé ni pour un téléchargement, ni
pour une signature, ni pour une écriture dans Zot, Forgejo ou le cluster. La brique 06 reste close ; un additif daté y
renvoie ici.

**Heures** : comptées depuis 2026-11-26T13:49:44Z, première heure lue de la brique. La lecture faite avant, depuis la réponse du
propriétaire, n'a pas d'heure et n'est pas comptée.

## Pourquoi

Le deb en service (`60f25f5c`, révision 1.0.0-2 de la 06) est compilé avec `golang-1.24-go` 1.24.4-1 de trixie. Le scan
y trouve `GO-2026-6859` sur `stdlib@1.24.4`, en classe C : aucun VEX n'est possible
([relevé de la 07c](../07c-reconstruction-go/resultats/deb-go-6859.log)). La 07c a repéré `golang-1.26-go`
1.26.11-1~bpo13+1 dans trixie-backports (lu, pas mesuré dans un index vérifié).

## Seuil

Un deb de sample-app compilé en Go 1.26.11 de trixie-backports, construit par la plateforme (sbuild sous Kata, hors
réseau, fermeture vérifiée contre le verrou), signé (Chains, OpenPGP de la 09), admis par la porte, scanné par le CronJob
`scan/scan-sample-app-deb` sans entrée `stdlib@1.24.4`.

## Contrainte qui décide du prix (lue dans le dépôt)

- `prefetch-deb` ([tâche](../06-deb-sbuild/builder/prefetch-deb.yaml)) prend chaque paquet par son chemin `pool/main/…`, à
  **un seul instantané** (`INSTANTANE`, aujourd'hui `20261105T000000Z`), avec le sha256 et la taille de la liste fixée par la
  pipeline signée. Elle ne lit que `dists/trixie/InRelease` et son `Packages.xz`.
- Le verrou ([`verrou-deb.txt`](../../packaging/verrou-deb.txt), 162 lignes) contient aussi les paquets de la racine
  (`base-files`, `bash`…). Les paquets de backports sont dans le même pool (`pool/main/g/golang-1.26/`, à vérifier).
- Trois voies, à départager par la mesure de l'étape 1 :
  - **(ii) un seul instantané récent**, si les 162 lignes du verrou y sont encore à l'identique : la tâche `prefetch-deb`
    reste intacte ; seules changent les entrées des pipelines (instantané, InRelease, liste) ;
  - **(i) deux instantanés** (trixie au 05/11, backports récent) : la tâche change, donc re-signature, nouveau bundle et
    `taches.yml` de la porte ;
  - **(iii) tout résoudre à nouveau** à l'instantané récent : verrou, racine de sbuild (S4a) et fermeture refaits.
  Le choix entre (i) et (iii) revient au propriétaire si (ii) est impossible.

## Carte (à sec, aucune étape lancée)

| Étape | Contenu | Écrit dans | Accord |
|---|---|---|---|
| 1 | Relevé des index à `20261126T000000Z` ([script](index-instantane.sh)) : clés de ftp-master, InRelease et `Packages.xz` de trixie et trixie-backports, verrou comparé | cache de l'hôte | **téléchargement** |
| 2 | Voie d'instantané | — | choix si (ii) impossible |
| 3 | `debian/` en correctif : `Build-Depends` sur Go 1.26 (selon l'index : `golang-go` de backports ou `golang-1.26-go` et `PATH`), `golang-1.26-src` dans `rules`, changelog 1.0.0-3 | dépôt (correctif) | — |
| 4 | Verrou dérivé d'un build en réseau (voie S1/S2 de la 06), `.buildinfo` | cluster (pod), cache | nommé |
| 5 | Artefact de packaging (S4c), fermeture (S4b), pipelines re-signées, build S4d sous Kata, porte | Zot, cluster | nommés (écritures, signatures) |
| 6 | Signature OpenPGP de la 09 | Zot | nommé |
| 7 | Cible du CronJob `scan-sample-app-deb`, scan | cluster | nommé |
| 8 | VEX du deb, s'il est lié au digest : nouveau VEX signé | Zot | nommé |
| 9 | 13a : licence de la stdlib relue sur le copyright de `golang-1.26-src` (traduction « Go » → `BSD-3-Clause` validée sur 1.24) | dépôt | relecture du propriétaire |
| 10 | Rejeu de la 10 sur le deb, VSA | Zot, domaine de rejeu | nommé (VSA) |

Témoin prévu, sans coût : le nouveau verrou avec l'ancien `rules` doit faire échouer le build (`dpkg-query` sur
`golang-1.24-src`, voulu par l'axe 1 de la 13a).

Le rejeu de la 10 impose 24 h d'écart : c'est un délai de calendrier, pas de l'effort.

## Estimation

**16 h, seuil de décision 32 h** (règle des 2×). Fondée sur la révision 1.0.0-2 de la 06, même opération sans changement
de fermeture : 71 commits entre 2026-11-13T14:04:42Z et 2026-11-16T22:02:09Z (calendaire) ; cœur S3 à S4d le 14/11 de
21:57:18Z à 23:11:01Z, S4d3 le 15/11 de 20:24:36Z à 20:39:34Z, S5 le 16/11 de 15:09:15Z à 15:40:27Z (heures lues dans
les messages de commit). S'y ajoutent ici : instantané et fermeture, scan, VEX, licence, rejeu. C'est une estimation,
pas une mesure.

## Additif (note de 2026-11-26T13:53:06Z) : prix vérifié dans le dépôt, après relecture du conseiller

Ce qui précède n'est pas réécrit ; ces points le corrigent ou le complètent.

- **Épinglages à reprendre** : 31 fichiers de scripts ou de configuration (hors `resultats/`) citent l'instantané
  `20261105T000000Z` (13), l'InRelease `0584fba3` (9), le deb en service `60f25f5c` (14) ou l'artefact de packaging
  `f0ed7a71` (3) ; un fichier peut en citer plusieurs. La révision 1.0.0-2 de la 06 a demandé sept correctifs d'épinglage
  (1, 1 bis, 2 à 5, puis 6). Chaque valeur qui change ici en appellera autant ; c'est une ligne de la carte à part entière.
- **VEX lié au digest** : `poc/bricks/07a-sbom-grype/vex/sample-app-deb-60f25f5c.json` porte le digest du deb. Un deb
  nouveau demande un VEX nouveau, signé (accord nommé).
- **Origine du verrou** (lue dans l'en-tête de `s4c.sh`) : `Installed-Build-Depends` du `.buildinfo` de S2, rapprochés de
  `Packages`. L'étape 4 (build en réseau) suit ce précédent. Alternative **non vérifiée** : compléter le verrou par les
  `Depends` de `golang-1.26-go` relevés à l'étape 1, sans build en réseau ; rien ne dit encore que sbuild s'en contente.
- **Témoin** : il n'est pas « sans coût », comme écrit plus haut : c'est un build de plus en pod (S3 a duré environ
  12 à 13 min les 14/11) et il demande son accord.
- **trixie-backports comme source** : son suivi de sécurité n'est pas celui de trixie. Un verdict au doc 04 (règle « rien
  de Risqué ») est à établir avant tout usage dans la plateforme ; ajouté à la carte avant l'étape 3.
- **Estimation** : les 71 commits cités comprennent des commits de la 13a et de la 05, dont la borne du 16/11 à
  22:02:09Z. L'effort de la révision 1.0.0-2 n'est pas mesuré d'un seul chiffre. **16 h et le seuil de 32 h sont une
  proposition**, à confirmer par le propriétaire.

## Additif (note de 2026-11-26T13:57:21Z) : étape 1 faite, voie (ii) impossible

*Retouche (note de 2026-11-26T14:00:20Z) : impossible **à `20261126T000000Z`** seulement ; sonde à un instantané antérieur au 21/11 préparée, voir l'additif suivant.*

[Résultat](resultats/index-instantane-predictions.md) : index vérifiés (10 cas, 0 écart) ; `golang-1.26-go` et
`golang-1.26-src` 1.26.11-1~bpo13+1 présents, `golang-1.26-go` ne dépend que de `golang-1.26-src`. Mais 17 des 158
lignes hors Go du verrou ont changé dans trixie depuis le 05/11 : un seul instantané récent ne suffit pas. Choix posé au
propriétaire entre (i) deux instantanés (tâche `prefetch-deb` modifiée et re-signée, reste du verrou inchangé) et (iii)
tout résoudre à nouveau (verrou, racine de sbuild, fermeture). Dans backports, `golang-go` pointe vers Go 1.27.

## Additif (note de 2026-11-26T14:00:20Z) : sonde avant la version ponctuelle 13.8

L'InRelease de trixie ne change qu'aux versions ponctuelles : 13.7 à l'instantané du verrou, 13.8 depuis le 21/11/2026
à 09:15:44 UTC. Si `golang-1.26-go` 1.26.11-1~bpo13+1 était déjà dans backports avant ce changement, un instantané pris
juste avant contient les 162 lignes du verrou et le paquet Go : la voie (ii) tiendrait, tâche `prefetch-deb` intacte et
peut-être `INRELEASE` inchangé. Sonde à `20261121T080000Z` préparée, [prédictions](resultats/index-sonde-predictions.md) ;
elle demande un nouvel accord de téléchargement (4 fichiers, aucun `.deb`, clés reprises du passage du 26/11).

## Additif (note de 2026-11-26T14:05:00Z) : sonde faite, voie (ii) à `20261121T080000Z`

[Résultat](resultats/index-sonde-predictions.md) (11 cas, 0 écart) : à cet instantané, l'InRelease de trixie est celui du
verrou (`0584fba3`, 13.7), les 162 lignes y sont à l'identique et les deux paquets Go 1.26.11 de backports y sont, avec
les sha256 du 26/11. La tâche `prefetch-deb` reste intacte ; ni (i) ni (iii) ne sont nécessaires.

Suite, à sec : verdict docs/04 de trixie-backports ; correctifs de `debian/` (dépendre de `golang-1.26-go` nommément,
chemin du `go` 1.26, `golang-1.26-src` dans `rules`, changelog 1.0.0-3) et du verrou (4 lignes Go remplacées par 2) ;
balayage des épinglages de l'instantané.

## Additif (note de 2026-11-26T14:06:51Z) : santé de golang-1.26 dans backports

[Résultat](resultats/sante-golang-bpo-predictions.md) : paquet actif (21 entrées en 12 mois, équipe et au moins 5
Uploaders `@debian.org`), mais backports ne reçoit Go 1.26 que par paliers (3 versions sur au moins 12) et le
security-tracker n'y suit pas trixie-backports. *(Corrigé par l'additif suivant : le compte « 3 sur 12 » est faux.)* Verdict proposé : **À surveiller**, avec plan de sortie. Réponse du
propriétaire attendue avant toute inscription au doc 04 et avant les correctifs de `debian/`.

## Additif (note de 2026-11-26T14:10:58Z) : historique de golang-1.26, correction

[Résultat](resultats/historique-golang-predictions.md) : backports a reçu **9 versions** de golang-1.26 depuis mai, toutes
les versions mineures de Go sauf 1.26.6, en 2 à 10 jours après unstable. Le « par paliers, 3 sur au moins 12 » de
l'additif précédent est faux. Signataires distincts : 2 sur 6 mois, 3 sur 12. `go` sous `/usr/lib/go-1.26/bin/` (lu dans
`rules` et `.install`, nom du binaire déduit). Aucun paquet restant du verrou ne dépend de Go ; `porte.rego` ne lit pas
l'URI de l'instantané. Verdict proposé maintenu : **À surveiller**, avec plan de sortie ; choix du propriétaire attendu.

## Chiffrage de Go amont dans la chaîne deb (note de 2026-11-26T14:35:34Z, lecture du dépôt, rien mesuré)

Relevé de santé : [résultat](resultats/sante-go-amont-predictions.md). Ce qui change si le deb est compilé par Go amont
(`go1.26.11`, archive de go.dev déjà vérifiée par la 07c) au lieu d'un paquet Debian :

- **Entrée dans la fermeture de sbuild** : sbuild résout les `Build-Depends` dans la fermeture de `.deb` (`--extra-package`,
  `construire-deb.yaml`) ; une archive de Go n'est pas un `.deb`. Trois voies, toutes nouvelles :
  - (a) Go dans la racine de sbuild : crochet de mmdebstrap dans `construire-builder` (S4a : variante buildd sans `--include`
    aujourd'hui), donc image de builder reconstruite et re-signée ;
  - (b) Go en composant du paquet source (`orig-go.tar.gz`, format 3.0 quilt) : le `.dsc` l'épingle par sha256, le paquet
    source grossit d'environ 67 Mo, une tâche de prefetch doit le fournir ;
  - (c) un `.deb` local qui emballe Go amont : un paquet de plus à construire, signer et suivre.
- **`Static-Built-Using` (axe 1 de la 13a)** : `rules` le tire de `dpkg-query` sur `golang-1.24-src`. Go amont n'a pas de
  paquet source Debian : le champ disparaît ou s'écrit à la main, hors de la convention de Debian. L'axe 1 est à revoir.
- **Licence de la stdlib (13a)** : `paquets.sh` lit le copyright DEP-5 de `golang-1.24-src` dans la fermeture (ligne 16).
  Avec Go amont, il faut lire la `LICENSE` de l'archive : étape `stdlib` de la 13a à réécrire.
- **`.buildinfo`** : `Installed-Build-Depends` ne nomme que des paquets dpkg. Avec (a) ou (b), le compilateur n'y figure
  plus ; sa trace passe par le digest de l'image de builder (a) ou par le `.dsc` (b), dans la provenance de Chains.
- **Rejeu du deb (S6b, 10)** : `rebuild_deb.sh` a déjà Go officiel dans le domaine de rejeu, mais pour `vendor/` seulement
  (ligne 77) ; il reconstruit la racine de sbuild avec les options de `construire-builder` et `verifier_deb.py` contrôle
  les lignes clés des tâches : (a) ou (b) changent ces lignes et la racine.

Comparaison (ordre de grandeur, **non mesuré en heures**) : backports = 2 lignes de verrou, le chemin du `go` dans `rules`,
l'instantané des pipelines ; Go amont = l'une des voies (a) à (c), plus l'axe 1 et l'étape `stdlib` de la 13a et le rejeu.
L'estimation de 16 h vaut pour backports ; Go amont la dépasserait, sans chiffre fiable avant une carte de la voie choisie.

## Additif (note de 2026-11-26T14:38:39Z) : chiffrage d'une voie de Go amont, et ce qui départage

- **Voie chiffrée : (a), Go amont dans la racine de sbuild.** Précédents archivés : S4a de la 06 (carte à 22:37:29Z, troisième
  passage tenu à 23:32:33Z le 10/11, environ 1 h, sans compter provenance et comparaison faites ensuite) ; étape 3 de la 07c
  (image de build de la voie D prédite puis poussée en quelques minutes le 24/11, sur un script existant). S'y ajoutent ici :
  entrée vérifiée de l'archive de Go dans la pipeline des builders, `construire-builder` modifiée et re-signée, liste revue
  de la porte, `rules` sans `Static-Built-Using` Debian, étape `stdlib` et axe 1 de la 13a, lignes de `verifier_deb.py` et de
  `rebuild_deb.sh`. **Proposition : 6 à 12 h de plus que backports, soit 22 à 28 h pour la brique** (seuil actuel 32 h).
- **Crédit oublié** : sans backports, l'instantané `20261105T000000Z` ne change pas ; les 13 fichiers qui le citent restent tels
  quels. Le verrou perd seulement ses 4 lignes Go.
- **Ce qui départage** (lecture, pas mesure) : la traçabilité du compilateur dans les métadonnées Debian du deb
  (`.buildinfo`, `Static-Built-Using`, DEP-5 de la stdlib), retenue par le propriétaire pour la 13a. Backports la garde ; Go
  amont la remplace par le digest de l'image de builder dans la provenance de Chains. Côté intégrité, les deux `.deb` de
  backports passent par les mêmes clés d'archive que les 158 autres paquets ; côté suivi, backports suit Go amont en 2 à
  10 jours. Go amont : reproductibilité de l'archive lue (gorebuild), Scorecard 6,2, aucun verdict au doc 04.
- Les deux voies quittent Go 1.26 à la sortie de Go 1.28 : un passage à 1.27 sera à décider dans les deux cas.

## Décision : direction Go amont, sous conditions (note de 2026-11-26T14:47:25Z)

**Transmise par la session forkée** « btw: quelle est la question ? » (non tapée ici). Réponses du propriétaire citées
verbatim par elle : « ok dis le à l'autre session », puis « avant tu as raison, faisons validé par l'advisor ». Elles
répondent à la recommandation du fork « Go amont, à trois conditions » (vérifier la signature `.asc`, inscrire un verdict
de Go amont au doc 04, accepter de reconstruire l'image de builder à chaque version de Go). Le conseiller du fork a validé
la direction et ajouté des conditions. **Interprétation consignée ici** : direction « Go amont » retenue pour le deb ; ce
choix ne vaut accord pour aucun téléchargement (clé `.asc` comprise), aucune signature, aucune écriture dans Zot ou le
cluster, aucune poussée.

**Conditions avant toute re-signature** (relayées) :
1. banc à sec de faisabilité : sbuild hors réseau avec un Go hors paquet dans la racine de sbuild (voie a), non compté dans
   les 22 à 28 h ; s'il échoue, **repli sur backports, voie (ii) mesurée** ;
2. signature `.asc` de go1.26.11 vérifiée (due aussi pour l'image de la 07c en service) ; la clé est un téléchargement ;
3. verdict de Go amont au doc 04, proposé au propriétaire ;
4. 13a : Go amont rouvre la décision du propriétaire sur l'axe 1 (`Static-Built-Using`) : question à lui poser ;
5. question ouverte, non ouverte ici : le rpm (05) est compilé avec le Go de Rocky ;
6. estimation et seuil à refixer par le propriétaire (16 h jamais confirmées ; chiffrage de la voie a : 22 à 28 h).

**Corrections relayées, à ne pas écrire comme des faits** : le rapport de gorebuild est publié par go.dev, donc par l'équipe
Go, son indépendance n'est pas établie ; le coût récurrent n'est mesuré pour aucune voie (pour backports, tout Go arrivé
après le 21/11 tombe sur trixie 13.8 et ses 17 lignes changées, I7) ; « vérifiable de bout en bout » n'est pas vérifié
(au 10/11, `porte.rego` ne jugeait pas la provenance de `BUILDER` ; état actuel à lire) ; « le Go de trixie est le pire
des trois » n'est pas établi (archive de sécurité de Debian non lue).

**Constat pour la condition 1 (lu le 26/11)** : l'hôte n'a ni sbuild ni mmdebstrap ; la racine de S1 (`racine.tar`), que
l'étape lintian de la 06 extrayait, n'est plus dans le cache (seuls `Packages` et `hote/` restent sous `s1-06/`). Le banc
demande donc soit l'image de builder de la plateforme, soit un pod, soit une installation : forme à choisir.

## Additif (note de 2026-11-26T14:52:56Z) : banc de faisabilité, sonde P0 non tenue

Le banc ne peut pas tourner sur l'hôte sous la forme `chroot` : sbuild en mode unshare n'y crée pas son espace de noms
([résultat](resultats/banc-go-amont-predictions.md), cause déduite). Ni repli (le témoin n'a pas tourné) ni relance.
Formes possibles : pod sous Kata sur le modèle de S3 (fidèle, accord nommé, plus « à sec ») ; conteneur rootless sur l'hôte
qui fait `pivot_root` (podman, non mesuré, nouvelle sonde). Préparé aussi : l'émetteur de la signature `.asc`
(condition 2), accord de téléchargement à demander. Estimation, verdict au doc 04 et axe 1 de la 13a : après le banc.

## Additif (note de 2026-11-26T15:27:31Z) : banc de faisabilité tenu

[Résultat](resultats/banc-go-amont-predictions.md) : témoin = deb en service (`f66bbeb2`) ; deux builds Go amont identiques
(`c665ebea`), binaire en `go1.26.11`, hors réseau ; `.buildinfo` et `Static-Built-Using` ne nomment plus le compilateur ;
négatif en échec, cause non lue. Condition 1 remplie : pas de repli. Restent les conditions 2 (`.asc`, accord de
téléchargement), 3 (verdict de Go amont au doc 04), 4 (axe 1 de la 13a), 6 (estimation et seuil). À noter pour la
suite : `porte.rego` ne juge pas la provenance de l'image de builder, qui porterait Go amont (bibliothèque
Conforma non relue sur ce point).

## Additif (note de 2026-11-26T15:36:54Z) : condition 2 remplie

Signature `.asc` de go1.26.11 **vérifiée** ([résultat](resultats/asc-cle-predictions.md)) : sous-clé `0E225917…C264648F`
de la clé « Google Inc. (Linux Packages Signing Authority) », GOODSIG et VALIDSIG sur l'archive de la 07c. Rattachement à
l'équipe Go lu, pas prouvé (go.dev ne nomme pas la clé). Restent : verdict de Go amont au doc 04 (condition 3), axe 1 de la
13a (condition 4), estimation et seuil (condition 6), rpm en question ouverte (condition 5).

## Additif (note de 2026-11-26T15:39:54Z) : verdict de Go amont proposé, ADR 0004

[Proposition](resultats/verdict-go-amont.md) : grille case par case ; deux options, « À surveiller, chemin critique » (règle,
plan de sortie backports qui vieillit) et « Sain, mais un seul éditeur » (précédent de Grafana et Loki). Délai de correction
des CVE et employeurs non mesurés. Rien d'inscrit au doc 04 avant la réponse du propriétaire. Additif daté à l'ADR 0004.
Suite prévue avant la question sur l'axe 1 : lintian sur le deb de go-1, sur l'hôte avec la racine de la 06.

## Additif (note de 2026-11-26T15:42:18Z) : condition 3 remplie

Verdict de Go amont inscrit au doc 04 : **À surveiller, chemin critique** (décision du propriétaire « À surveiller », verbatim, sur la question « Quel verdict pour Go amont au doc 04 ? »), avec son plan de sortie (backports,
voie (ii), qui vieillit ; aucun pour l'image). Suite : lintian sur le deb de go-1, puis la question de l'axe 1.

## Additif (note de 2026-11-26T15:43:53Z) : lintian sur le banc

[Résultat](resultats/lintian-go-predictions.md) : sources T et G refaites sur l'hôte à l'identique des pods ; deb go-1 :
**`E: statically-linked-binary`** (absent pour le témoin) ; source G non reconnue comme paquet Go par lintian ; le champ
`Static-Built-Using` vide n'est pas signalé. Question suivante : l'axe 1 de la 13a (condition 4).

## Additif (note de 2026-11-26T15:46:55Z) : axe 1 de la 13a, éléments de décision

Lus ([détail](resultats/lintian-go-predictions.md)) : lintian exempte un binaire statique Go seulement si un indice désigne
un Go de Debian (`Static-Built-Using`/`Built-Using` en `golang-X.Y`, `Build-Depends` en `golang-go | golang-any`, section ou
nom `golang`) ; un champ écrit à la main serait faux, écarté ; le scan lit `stdlib` dans le binaire ; lintian ne bloque pas
la plateforme. L'axe 2 (notices de la stdlib en `Comment:` de `debian/copyright`) est rouvert aussi. Point ouvert du doc 04 :
aucun plan de sortie mesuré pour Go amont dans l'image.

## Décision sur l'axe 1 de la 13a (note de 2026-11-26T15:51:20Z)

Décision du propriétaire « Sans champ, dérogation », verbatim, sur la question « Que faire de l'axe 1 (Static-Built-Using) ? ». Pour le deb compilé par Go amont : pas de `Static-Built-Using` (ni règle
`override_dh_gencontrol`, ni ligne `${misc:Static-Built-Using}` dans `debian/control`) ; dérogation lintian
`statically-linked-binary` à justifier dans `debian/sample-app.lintian-overrides` ; le compilateur se retrouve par la
provenance de l'image de builder et par le binaire (`go version -m`, lu aussi par le scan). Condition 4 remplie.

Rouvert, non décidé : l'**axe 2** (notices de la stdlib en `Comment:` de `debian/copyright`) : elles devront venir de
l'archive amont (`LICENSE`, `PATENTS`) et non plus de `golang-1.24-src`. Question ouverte, non ouverte ici (condition 5) :
le rpm (05) reste compilé avec le Go de Rocky.

## Carte de mise en œuvre de Go amont, voie (a), et seuil réécrit (note de 2026-11-26T15:55:55Z, à sec, rien lancé)

**Seuil réécrit** (remplace celui de l'ouverture, qui nommait trixie-backports) : un deb de sample-app compilé par Go amont
(go1.26.11, archive vérifiée par sha256 et `.asc`) dans la racine de sbuild de l'image de builder construite par la pipeline
de la plateforme, signé (Chains, OpenPGP de la 09), admis par la porte, scanné par le CronJob `scan/scan-sample-app-deb`
sans entrée `stdlib@1.24.4`.

**Forme** : pipeline `builder-sbuild` de la plateforme (décision 4 du 10/11 : `builders/` construit par une pipeline, « et
non poussé par l'hôte »). Le modèle de la voie D (image de build assemblée sur l'hôte et poussée par `crane copy`,
`pousser-builder.sh`, sans provenance de Chains) rouvrirait cette décision et retirerait la provenance sur laquelle repose
l'axe 1 : non retenu.

**Entrée de Go dans la pipeline** (lu) : `builder-sbuild` n'a que `prefetch` (`prefetch-deb`, limité à snapshot.debian.org et
`pool/main/*.deb`) et `construire` (`construire-builder`). Le précédent est `preparer-deb`, qui tire par digest un artefact
`entrees/` poussé par l'hôte (`packaging-deb`) et en donne le digest en résultat `PACKAGING_ARTIFACT_INPUTS`, lu par Chains.
Même forme ici : l'archive Go poussée par l'hôte sous `entrees/` (accord nommé), tirée par digest dans la pipeline, résultat
`*_ARTIFACT_INPUTS` ; pas de sortie réseau nouvelle. Le digest de couche d'un fichier poussé seul par oras est le sha256 du
fichier (par construction d'oras, **non mesuré**) : il vaudrait `9849f4e0…`.

| Étape | Contenu | Écrit dans | Accord |
|---|---|---|---|
| 1 | Scan sur l'hôte du deb du banc `c665ebea` (Grype hors ligne, base lue dans Zot, comme `banc-hote.sh` de la 07c) : 0 `stdlib` attendu | — | aucun (lecture de Zot) |
| 2 | `debian/` en correctif (dans le dossier de la brique) : `Build-Depends` sans golang, `PATH`, pas de `Static-Built-Using`, dérogation lintian justifiée, `copyright` (axe 2 : notices de l'archive amont, à lire), changelog 1.0.0-3 ; verrou à 158 lignes ; lintian-go.sh sur la variante finale | dépôt | — ; axe 2 : relecture du propriétaire |
| 3 | Archive Go sous `entrees/` | Zot | nommé |
| 4 | `construire-builder` modifiée (tirage par digest, ajout de Go à la racine comme le banc, `tar -r`), pod d'essai, puis signature ; liste revue de la porte | Zot (bundles), dépôt | nommés (signatures) |
| 5 | Pipeline `builder-sbuild` re-signée, passage : nouvelle image de builder ; racine prédite `6e91a3c7…` si l'ajout est celui du banc | Zot, cluster | nommés |
| 6 | Artefact de packaging (S4c), fermeture deb à 158 paquets (S4b), `construire-deb` re-signée (nouvelle image), pipelines deb re-signées, build S4d, porte | Zot, cluster | nommés |
| 7 | Signature OpenPGP de la 09 ; cible du CronJob `scan-sample-app-deb` ; scan ; VEX neuf si des entrées restent | Zot, cluster | nommés |
| 8 | 13a : `paquets.sh` étape `stdlib` sur la `LICENSE` de l'archive amont ; bascule M5 sans contrôle croisé | dépôt | — |
| 9 | Rejeu de la 10 sur le deb (S6b) : racine reconstruite dans le domaine avec Go amont ; 24 h d'écart (calendrier, pas effort) ; VSA | Zot, domaine de rejeu | nommé (VSA) |

**Réserves écrites d'avance** : la trace du compilateur passe par deux sauts (provenance du deb → image de builder → archive
Go), et `porte.rego` ne lit pas la provenance de l'image de builder (aucune règle planifiée ici : cela touche la décision C) ;
`c665ebea` n'est pas le deb final (`control`, `copyright`, dérogation et changelog changent) ; point ouvert du doc 04 : aucun
plan de sortie mesuré pour Go amont dans l'image.

## Estimation fixée (note de 2026-11-26T16:02:51Z)

Décision du propriétaire « 16 h, seuil 32 h », verbatim, sur la question « Quelle estimation pour la 07d (seuil de décision à 2×) ? ». **Estimation 16 h, seuil de décision 32 h** (règle des 2×), pour la brique entière depuis son
ouverture (13:49:44Z le 26/11). Condition 6 remplie. Effort au plus 1 h 30 environ à 15:55:55Z (somme des tranches de la
carte). Étape 1 de la carte lancée ensuite : [prédictions](resultats/scan-hote-predictions.md).

## Additif (note de 2026-11-26T16:05:08Z) : étape 1 faite

[Scan hors ligne](resultats/scan-hote-predictions.md) des deb du banc : témoin 145 entrées `stdlib@go1.24.4` ; deb Go amont
**0 entrée `stdlib`**, `GO-2026-6859` absente, 5 entrées sur chi (VEX du deb à prévoir). Mesuré sur le deb du banc, pas sur le
deb final.

## Étape 2 de la carte : correctif de `debian/` écrit à sec (note de 2026-11-26T16:06:39Z), NON APPLIQUÉ

[correctif-go-amont.patch](correctif-go-amont.patch) (122 lignes, contre `poc/packaging/debian` et `verrou-deb.txt`) :
- `control` : `Build-Depends` sans golang ; ligne `Static-Built-Using` retirée (axe 1) ;
- `rules` : `PATH` vers `/usr/local/go/bin` ; règle `override_dh_gencontrol` retirée ;
- `sample-app.lintian-overrides` (nouveau) : dérogation `statically-linked-binary`, justifiée en commentaire ;
- `copyright` (axe 2) : `Comment:` réécrit pour Go amont go1.26.11 (archive et sha256 nommés) ; **les quatre notices tierces
  gardées telles quelles**, renommées « Notice 2, 3, 8, 9 », après lecture des sources de go1.26.11 : Moshier (12 fichiers,
  `math/cmplx`, `math`), Sun Microsystems (15, `math`), Lucent, Vita Nuova, Forsyth et Ellis (69 à 70, surtout `cmd/link` et
  `cmd/internal`, et `runtime/vlrt.go`). Quelles notices s'appliquent au binaire n'est pas refait sans le DEP-5 de Debian
  (règle des paragraphes de la 13a) : **à relire par le propriétaire** ;
- changelog : entrée 1.0.0-3 datée du 26/11/2026 16:06:19 UTC (donc nouveau `SOURCE_DATE_EPOCH` : le deb final ne sera pas
  `c665ebea`) ;
- verrou : 158 lignes (4 paquets Go retirés).
Non mesuré : lintian sur ce correctif (le binaire demande un build) ; `dh_lintian` installe la dérogation (lu dans debhelper,
non vérifié sur un build).

## Axe 2 validé (note de 2026-11-26T16:10:10Z)

Décision du propriétaire « Je valide », verbatim, sur la question « Valides-tu le copyright du correctif (axe 2) ? ». Le `copyright` de [correctif-go-amont.patch](correctif-go-amont.patch) est retenu tel quel
(Comment pour Go amont go1.26.11, quatre notices gardées). Le correctif reste NON APPLIQUÉ jusqu'à l'étape 6.
Étape 3 préparée : [prédictions](resultats/entree-go-predictions.md).

## Additif (note de 2026-11-26T16:11:17Z) : étape 3 faite

Archive Go amont publiée dans Zot sur accord : `entrees/builders/go@sha256:2dfbca42…` (couche `9849f4e0…`, le sha256 de
go.dev) ; [résultat](resultats/entree-go-predictions.md). Suite : étape 4.

## Étape 4 préparée à sec (note de 2026-11-26T16:22:30Z)

Écart à la carte : le tirage ne peut pas se faire dans `construire-builder` (sans réseau, témoins Zot, pas d'oras). Une
tâche `preparer-builder` tire l'archive et la passe par le workspace `go` ; `construire-builder` revérifie le sha256 et ajoute Go
comme le banc. Variante dans [builder/](builder/), gabarits de la 06 inchangés ; [prédictions](resultats/builder-go-predictions.md).

## Additif (note de 2026-11-26T16:32:10Z) : essais de l'étape 4 tenus

Sur accord du propriétaire. `preparer-builder` tire l'archive par lecture anonyme et refuse un sha256 faux. Dans un pod Kata
root, `construire-builder` 07d ajoute Go au chroot de l'image en service et obtient **`6e91a3c7…`, comme le banc**. Manifeste
prédit pour l'étape 5 : `627a3614…`. [Résultats](resultats/builder-go-predictions.md). Suite : signatures (accord nommé).

## Additif (note de 2026-11-26T17:04:12Z) : tâches de l'étape 4 signées

Accord « J'autorise ». Le premier passage s'est arrêté sur la comparaison, parce que tkn ajoute `resources: {}`. La signature
de `preparer-builder` (17:01:20Z) a été gardée, non refaite ; `construire-builder` 07d a été signée une fois (17:03:54Z). Bundles
prédits : `b4635986…` et `ee7e49ac…`. [Résultats](resultats/builder-go-predictions.md). Suite : bundles dans Zot (accord).

## Additif (note de 2026-11-26T17:09:51Z) : bundles dans Zot, liste revue modifiée dans git

Accord « Pousse » : bundles `preparer-builder@b4635986…` et `construire-builder@ee7e49ac…` poussés, égaux aux digests
prédits. Liste revue (`08-trust-plane/politique/porte/taches.yml`) : les deux références ajoutées à la main (commit à relire par
le propriétaire) ; `construire-builder@746c2e11` (06, a construit l'image en service `749d746c`) gardée **en attendant sa
décision**. La copie de la liste dans le cluster (ConfigMap `porte`, posée par `politique.sh`) n'est pas changée.

## Décision (note de 2026-11-26T17:43:50Z) : ancienne référence de `construire-builder` gardée

Décision du propriétaire « Garde les deux », verbatim, sur la question « Pour construire-builder@746c2e11 dans la liste revue :
on la garde jusqu'à l'étape 6 ? ». `746c2e11` (06) et `ee7e49ac` (07d) restent listées toutes deux jusqu'à l'étape 6, et la
question revient à la clôture de la 07d. Étape 4 de la carte faite. Suite : étape 5 (pipeline `builder-sbuild` 07d signée,
passage, manifeste prédit `627a3614…`).

## Additif (note de 2026-11-26T18:56:24Z) : étape 5 préparée à sec

[`pipeline-go.sh`](pipeline-go.sh) rend la pipeline `builder-sbuild` 07d avec les quatre tâches de la liste revue
(`prefetch-deb@4dac0609`, `preparer-builder@b4635986`, `construire-builder@ee7e49ac`, `publier-image@d21931f3`), la référence
de l'archive Go et son sha256. Témoin de la 06 : même rendu que `s4a.sh` octet pour octet, bundle `5b9ca419` reproduit dans un Zot
jetable. Par rapport à la 06 : 31 lignes ajoutées, 2 modifiées (`runAfter` et bundle de `construire-builder`). `prealables`
(second passage, après correction du script) et `reseau` (lecture seule) sont tenus ; rien n'est signé ni poussé. Prédictions du
PipelineRun écrites d'avance, dont le manifeste `627a3614…` ; un seul passage prévu. [Résultats](resultats/pipeline-go-predictions.md).
Suite : signature de la pipeline, puis bundle, puis PipelineRun, chacun sur accord nommé.

## Additif (note de 2026-11-26T19:00:58Z) : dry-run serveur, E8 réécrite

Sur avis du conseiller : étape `admission` ajoutée, la pipeline rendue passe le webhook de Tekton en dry-run serveur, et rien
n'est créé (P7 tenue). E8 est réécrite avant tout lancement : l'échantillonneur de fond de `/w` sous-estime le pic (06 : 397 Mo
contre 1 137 Mo en mesure ponctuelle) ; la prédiction porte maintenant sur les mesures ponctuelles (1 203 et 1 604 Mo).
[Résultats](resultats/pipeline-go-predictions.md).

## Additif (note de 2026-11-26T19:03:08Z) : pipeline de l'étape 5 signée

Accord « J'autorise ». La pipeline `builder-sbuild` 07d est signée une fois (19:02:52Z) par la clé des tâches, vérifiée par la
clé publique ; son contenu est égal au gabarit rendu, la copie altérée est refusée. Signature versionnée :
[`builder/builder-sbuild.signee.yaml`](builder/builder-sbuild.signee.yaml). Bundle prédit dans un Zot jetable (témoin de la 06
`5b9ca419` reproduit) : `tekton/pipelines/builder-sbuild@sha256:271dbb2f…`. [Résultats](resultats/pipeline-go-predictions.md).
Suite : bundle dans le vrai Zot (accord), mesure réseau Kata (accord), puis PipelineRun (accord).

## Additif (note de 2026-11-26T19:08:41Z) : bundle de la pipeline dans Zot

Accord « J'autorise » : `tekton/pipelines/builder-sbuild:07d`, deux poussées, digest `271dbb2f…` égal au digest prédit.
Suite : mesure réseau Kata (`kata.sh reseau`, reste de la reprise après redémarrage, accord), puis code et accord du PipelineRun.

## Additif (note de 2026-11-26T19:56:33Z) : code du PipelineRun, mesure réseau Kata

`pipeline`, `provenance` et `comparaison` sont écrites à sec dans `pipeline-go.sh` ; elles contrôlent E1 à E12 et ne sont pas lancées.
La mesure réseau Kata (`kata.sh reseau`, dernier contrôle de la reprise après le redémarrage de l'hôte, accord « J'autorise »)
donne les mêmes 25 constats qu'au 23/11 ; pods et politique de mesure retirés. Suite : PipelineRun (accord nommé).

## Additif (note de 2026-11-26T20:02:16Z) : étape 5 faite, image de builder avec Go amont publiée

Accord « J'autorise ». PipelineRun `s5-07d-builder-1` réussi en 3 min 46 s (19:57:37Z → 20:01:23Z), `construire` en Kata, les
trois autres tâches en runc, toutes sur `sc-build` ; `prefetch` et `preparer` en parallèle. Image publiée :
**`builds/builders/sbuild-debian13@sha256:627a3614…`, égale au digest prédit à l'étape 4** (pod d'essai indépendant). Racine et
chroot sans Go identiques à la 06 ; chroot avec Go `6e91a3c7…` (go1.26.11, entrées en 0/0) ; `/w` 1 202 et 1 604 Mo aux deux
mesures ponctuelles, `memory.peak` 2 357 383 168 octets. Chains a signé ; provenance vérifiée par cosign, archive Go
(`entrees/builders/go@2dfbca42…`) dans `resolvedDependencies` avec l'amorce, l'InRelease et les quatre bundles ; autre clé refusée.
Zéro écart sur E1 à E12. L'image en service `749d746c` est inchangée : aucune référence n'a encore changé. [Résultats](resultats/pipeline-go-predictions.md).
Suite : étape 6 (packaging, `construire-deb` et pipelines re-signées sur `627a3614`, build, porte).

## Étape 6, recensement à sec (note de 2026-11-26T20:17:39Z)

Rien n'est lancé dans le cluster ni écrit dans Zot ; lectures seules du cluster et calculs sur l'hôte, dans `~/.cache/supply-chain-poc/07d/`.

**Épingles de la chaîne deb en service** (lues dans le cache de la reprise du 23/11 et dans le cluster) : packaging
`f0ed7a71`, fermeture deb `bb7599a2` (162 paquets), pipeline `prefetch-deb-sample-app@bb18243b`, `preparer-deb@588617b8`,
`construire-deb@3726ff0b` (image `749d746c`), pipeline `sample-app-deb@ed471138` (celle du TriggerTemplate
`declencheurs/sample-app-deb`, donc du webhook et du CronJob `rattrapage-deb`, chaque minute), artefact `60f25f5c` (deb
`f66bbeb2`), cible du CronJob `scan/scan-sample-app-deb` par digest (`60f25f5c`). Le PipelineRun
`sample-app-deb-6391fd43…` du rattrapage existe : ceux de l'étape 6 porteront un autre nom.

**Correctif en place ou en variante** (mesuré à la main, à rejouer par le script de l'étape 6 avec journal) :
- témoin : une copie de `poc/packaging` de HEAD, poussée depuis un autre dossier par la commande de `s4c.sh`, redonne
  `f0ed7a71` deux fois. Le digest ne dépend pas de l'emplacement des fichiers ;
- `correctif-go-amont.patch` s'applique à une copie sans reste (`patch --dry-run`, puis 0 `.orig` ni `.rej`) ; verrou de 158
  lignes, égal au verrou actuel moins exactement `golang-1.24-go`, `golang-1.24-src`, `golang-go` et `golang-src` (`comm`),
  et égal octet pour octet à celui de la variante G du banc (`18272eb3…`) ;
- digest prédit de l'artefact de packaging corrigé : **`sha256:b11c99a9…`**, deux fois, quel que soit l'emplacement ;
- appliqué en place, le correctif arrêterait le rejeu de zéro à « 06 (S4c) » (`s4c.sh` : verrou recalculé du `.buildinfo` de S2,
  162 lignes, comparé au verrou du dépôt) ; `s4b.sh` (verrou tiré de `f0ed7a71` contre le dépôt) et `s4d.sh prealables`
  (`debian/` et verrou contre le dépôt) échoueraient ensuite (lu dans le code, non lancé), et `lintian.sh`, hors rejeu,
  mesurerait un `control` différent de HEAD. En variante, le rejeu reconstruit le deb 1.0.0-2,
  exposé à GO-2026-6859, tant que la bascule n'est pas faite : aucune étape de la carte ne la couvre.

**Porte** : `porte.rego` du cluster égal au dépôt. La liste de la ConfigMap `porte/porte` n'a pas trois références du dépôt :
`publier-essai@17b50c7c` (réserve écrite de la 07c), `construire-builder@ee7e49ac` et `preparer-builder@b4635986`. La poser
(comme `porte-taches.sh` de la 07c, clé `taches.yml` seule) ajouterait ces trois-là avec la nouvelle `construire-deb` : accord
de politique, à nommer. Le Job jugera le nouveau deb avec `ec` et refusera sur VSA et scan (contrôles 6 et 7) jusqu'aux étapes 7
et 9 : prédiction à écrire.

**KPI** : `releve-dates.py verifier` à 20:16:19Z : relevé identique à git (l'image de builder n'est pas un produit). Après le
nouveau deb, l'exportateur comptera ses épingles absentes du relevé (`kpi_pins_non_releves`, aujourd'hui 0 partout, sans alerte)
jusqu'au relevé réécrit et reposé sur sc-stockage (action sur la VM, accord). `627a3614` sera daté du premier commit qui l'écrit
hors résultats : `c351f016` (19:51:15Z, `pipeline-go.sh`), avant la publication de l'image (20:01:23Z) ; définition de la 20
inchangée, réserve.

**Suite** : question au propriétaire sur l'emplacement du correctif ; puis script de l'étape 6 (frère de `pipeline-go.sh`,
gabarits de la 06 rendus avec les nouvelles références, témoins de la 06 reproduits dans le Zot jetable, rien écrit sous
`s4b-06`, `s4c-06` ni `s4d-06`) et prédictions. Questions à poser avant la signature de `construire-deb` : sort de
`construire-deb@3726ff0b` dans la liste revue, et bascule des déclencheurs (`sample-app-deb-push`, `rattrapage-deb`) vers la
nouvelle pipeline.

## Décision (note de 2026-11-26T20:20:12Z) : correctif en variante dans la 07d

Décision du propriétaire « Variante dans la 07d », verbatim, sur la question « Où appliquer le correctif Go amont du packaging deb
pendant la 07d ? » (recommandation du conseiller). `poc/packaging/debian` et `poc/packaging/verrou-deb.txt` restent ceux de la
révision 1.0.0-2 ; la 06 et le rejeu de zéro ne changent pas. Le packaging corrigé vit dans
[`packaging/`](packaging/) (correctif appliqué à une copie de HEAD, même digest prédit `b11c99a9`). Écart à la carte : le
correctif n'est pas « appliqué » à `poc/packaging` à l'étape 6. **Réserves** : deux copies de `debian/` pendant la brique ; les
étapes 7 et 8 (09, 13a, lintian) liront la variante ; un rejeu de zéro reconstruit le deb 1.0.0-2 exposé tant que la bascule
n'est pas faite. La bascule en place (même digest) revient à la clôture de la 07d.

## Additif (note de 2026-11-26T20:29:16Z) : étape 6, première partie préparée à sec

[`deb-go.sh`](deb-go.sh) : `prealables` (hôte) tenu, P1 à P5 : témoin du packaging `f0ed7a71` reproduit depuis une copie,
variante = correctif appliqué à HEAD (verrou 158, moins les 4 paquets Go), packaging corrigé `b11c99a9` dans deux layouts ;
`construire-deb` de la 06 rendu sur `627a3614` (une ligne de différence, l'image) ; entrées d'essai (fermeture `bb7599a2` moins
4 fichiers, `debian/` et verrou de la variante, modes de `preparer-deb`) `077b88a8…`. `admission` (dry-run serveur du pod
d'essai) tenu, D1. Rien n'est créé ni écrit dans Zot. [Prédictions et résultats](resultats/deb-go-predictions.md) ; suite : pod
d'essai Kata sur `627a3614` (accord nommé), puis `analyse` (A1 à A7, dont le binaire égal à celui du banc et la dérogation lintian
installée).

## Additif (note de 2026-11-26T20:57:50Z) : pod d'essai du deb tenu

Accord « J'autorise ». Le pod Kata sur `627a3614` construit le deb 1.0.0-3 hors réseau : **`7d39e428…`**, binaire identique à celui
du banc (`go1.26.11`), sans `Static-Built-Using`, dérogation lintian installée (première mesure), `.buildinfo` sans Go ; digest
attendu de l'artefact `734e2abd…`. A1 à A7, 0 écart. sbuild 3,6 fois plus lent que dans le banc, cause non lue.
[Résultats](resultats/deb-go-predictions.md). Suite à sec : lintian et scan hors ligne du deb de l'essai, puis écritures sur
accord (packaging sous `entrees/sample-app/packaging-deb:07d`, fermeture à 158, signatures).

## Additif (note de 2026-11-26T21:02:02Z) : lintian, scan, publication du packaging préparée

lintian du deb de l'essai : code 0, `statically-linked-binary` dérogée (`O:`, l'`E:` du banc), `no-manual-page` comme le deb en
service ; un écart de forme de ma prédiction (6 lignes `N:` du commentaire de la dérogation, affichées par `--show-overrides`).
Scan hors ligne (base du 26/11) : 0 `stdlib`, `GO-2026-6859` absente, les 5 mêmes entrées chi que le banc (VEX à faire à l'étape
7). Étape `publier` écrite à sec (packaging corrigé sous `entrees/sample-app/packaging-deb:07d`, `s4c` intact) : accord nommé
demandé. [Résultats](resultats/deb-go-predictions.md).

## Additif (note de 2026-11-26T21:03:13Z) : packaging corrigé dans Zot

Accord « J'autorise » : `entrees/sample-app/packaging-deb@sha256:b11c99a972a873eace24d8090ad50ae45c40e1d9aa531629b97223219d68e1db`
(tag `07d`), relu par digest ; le tag `s4c` (`f0ed7a71`, en service) est inchangé. Suite : fermeture deb à 158 paquets (pipeline
`prefetch-deb-sample-app` rendue avec la liste de la variante, re-signée), à sec puis sur accords nommés.

## Additif (note de 2026-11-26T21:06:29Z) : fermeture à 158 paquets préparée à sec

[`fermeture-go.sh`](fermeture-go.sh) : pipeline `prefetch-deb-sample-app` de la 06 rendue avec la liste de la variante (4 lignes Go
retirées, rien d'autre) ; témoins de la 06 reproduits (rendu, signature, bundle `bb18243b`, fermeture `bb7599a2` repoussée depuis
l'hôte par la commande de `publier-fermeture`) ; fermeture prédite **`e47f8719…`**. [Prédictions](resultats/fermeture-go-predictions.md).
Suite : signature, bundle et deux PipelineRuns, chacun sur accord nommé.

## Additif (note de 2026-11-26T21:10:19Z) : fermeture à 158 paquets publiée

Accords « J'autorise » (signature, bundle `prefetch-deb-sample-app@83169ee0` sous `:07d`, deux PipelineRuns). Fermeture
**`builds/fermetures/sample-app-deb@sha256:e47f8719…`**, égale à la prédiction faite sur l'hôte, deux fois ; provenance vérifiée.
La fermeture en service `bb7599a2` est inchangée. [Résultats](resultats/fermeture-go-predictions.md). Suite : `construire-deb`
re-signée sur `627a3614` et pipeline `sample-app-deb` (questions sur `3726ff0b` et les déclencheurs avant la signature).

## Additif (note de 2026-11-26T21:15:13Z) : troisième partie préparée ; `3726ff0b` gardée

[`construction-go.sh`](construction-go.sh) : prealables tenus au troisième passage (deux arrêts sur des erreurs du script,
consignés). **`construire-deb@3726ff0b` reste dans la liste revue**, sans question au propriétaire : la provenance du deb en service
`60f25f5c`, la pipeline `ed471138` des déclencheurs et le rejeu de zéro (resté sur la chaîne de la 06, « Variante dans la 07d ») en
dépendent ; la retirer ferait refuser par la porte ce que la plateforme produit encore. La question revient à la clôture, avec la
bascule en place. **Déclencheurs** : non touchés ; leur bascule (gabarit, puis purge et passage du rattrapage) est un vrai choix,
posé avant la porte. Suite : signature de `construire-deb` (accord nommé).

## Additif (note de 2026-11-26T21:19:19Z) : construire-deb 07d dans Zot et dans la liste revue

Accords « J'autorise » : `construire-deb` 07d signée (21:16:07Z) et poussée, `tekton/tasks/construire-deb@sha256:fc29f221…`
(`:07d`), égale au digest prédit. Liste revue (`08-trust-plane/politique/porte/taches.yml`) : référence ajoutée à la main,
`3726ff0b` gardée ; **commit à relire par le propriétaire** ; ConfigMap `porte` inchangée. Suite : signature de la pipeline
`sample-app-deb` 07d (accord nommé).

## Additif (note de 2026-11-26T21:20:50Z) : pipeline sample-app-deb 07d dans Zot

Accords « J'autorise » : pipeline signée (21:19:52Z) et poussée, `tekton/pipelines/sample-app-deb@sha256:517161f1…` (`:07d`),
égale au digest prédit. Déclencheurs inchangés (`ed471138`). Suite, à sec : rejeu de `preparer-deb` sur l'hôte sur les artefacts
publiés, effet d'un deb neuf sur alertes et KPI, PipelineRuns (dry-run), puis accord nommé des PipelineRuns.

## Additif (note de 2026-11-26T21:24:38Z) : construction préparée, PipelineRuns à l'accord

Sections de `preparer-deb` rejouées sur l'hôte sur les artefacts publiés : fichiers et sha256 égaux aux entrées du pod d'essai
(un écart consigné : deux dossiers vides dans les entrées de l'essai, sans effet sur `construire-deb`). Étapes `admission` (tenue),
`pipeline`, `comparaison` et `provenance` écrites ; prédiction : deux PipelineRuns publient `734e2abd…` (deb `7d39e428`). Effets
prédits : aucune alerte nouvelle, épingles non relevées dans les KPI jusqu'au relevé reposé, porte non jouée.
[Prédictions](resultats/construction-go-predictions.md).

## Additif (note de 2026-11-26T21:39:37Z) : deb 1.0.0-3 en Go amont construit par la plateforme

Accord « J'autorise ». Deux PipelineRuns de `sample-app-deb@517161f1` publient **`builds/sample-app-deb@sha256:734e2abd6ea8db3c937776b58d139a56307b94396dac78ef1e89f87887bf6b97`**,
deux fois, égal au digest du pod d'essai ; deb `7d39e428…` (binaire en `go1.26.11`, sans Static-Built-Using) ; provenance signée
par Chains avec la fermeture à 158, le packaging corrigé et l'image Go amont. 0 écart. Aucune alerte ; KPI : 5 épingles non
relevées pour ce digest (relevé à reposer). Le deb en service reste `60f25f5c` (scan, déclencheurs, porte).
[Résultats](resultats/construction-go-predictions.md). Suite : porte (pose de la liste, accord de politique ; Jobs, accord) ;
question des déclencheurs.

## Additif (note de 2026-11-26T21:51:20Z) : liste revue posée dans la porte

Accord de politique « J'autorise » : la clé `taches.yml` de la ConfigMap `porte/porte` est égale à la liste du dépôt ; quatre
références ajoutées (`publier-essai@17b50c7c` de la 07c, `construire-builder@ee7e49ac`, `preparer-builder@b4635986`,
`construire-deb@fc29f221`), aucune retirée ; autres clés inchangées. Retour arrière : liste de `ef20de14`. Question des
déclencheurs posée au propriétaire (défaut proposé : à l'étape 7, avec la cible du scanner), sans réponse à ce jour.

## Additif (note de 2026-11-26T21:53:54Z) : étape 6 faite, porte jouée

Accord « J'autorise » (Jobs de la porte). Le deb neuf `734e2abd` passe `ec` sans violation, avec les cinq règles du PoC
(`construction_kata`, `fermeture_plateforme`, `image_signature`, `preparation_appariee`, `taches_vues`) et l'horodatage complet ; il
est refusé sur la VSA et le scan, absents jusqu'aux étapes 7 et 9, comme prévu. Le deb en service `60f25f5c` garde son verdict
(tout `ok`). **Étape 6 de la carte faite** : packaging `b11c99a9`, fermeture `e47f8719`, `construire-deb@fc29f221`, pipelines
`prefetch-deb-sample-app@83169ee0` et `sample-app-deb@517161f1`, deb `734e2abd` (deux passages, égal à l'essai), liste revue
posée dans la porte. Écarts consignés : lintian (forme de la prédiction), deux dossiers vides dans les entrées de l'essai, deux
erreurs de script corrigées avant mesure (`construction-go.sh prealables`). **Reste ouverte** : la bascule des déclencheurs (défaut proposé : étape 7, avec la cible du
scanner). Suite : étape 7 (signature OpenPGP de la 09, cible du CronJob de scan, scan, VEX du deb).

## Additif (note de 2026-11-26T21:58:25Z) : relevés après l'étape 6, réserves, préparation de l'étape 7

Relevés ([`releve-grafana.sh`](releve-grafana.sh), [journal](resultats/releve-grafana-etape6.log)) :
- **alertes** : aucune active après la pose de la liste et les Jobs de la porte ;
- **Loki** : lignes reçues pour tous les objets de l'étape 6 (sur 2 h : `essai-07d-deb` 10, `s6-07d-fermeture` 133, `s6-07d-deb` 185,
  `porte-07d-deb` 46 ; Events Kubernetes et journal système) ;
- **réserve** : la pose de la liste dans la ConfigMap `porte/porte` ne laisse **aucune trace dans Loki** (seules sources : Events
  Kubernetes et journal système ; un patch de ConfigMap ne crée pas d'Event, et l'audit de l'API n'est pas collecté) ; elle n'est
  consultable que dans git et dans `porte-go-poser.log` ;
- **objets laissés** : 4 PipelineRuns (`s6-07d-fermeture-1/2`, `s6-07d-deb-1/2`) avec leurs TaskRuns, pods terminés et PVC (28 PVC
  dans `builds`), 2 Jobs dans `porte`, comme aux passages précédents ;
- **disque** (stats du kubelet) : `sc-build` 9 Go libres sur 31 (12 après l'étape 5), `sc-stockage` 11 Go sur 31.

**Pour l'étape 7** (lu le 26/11, à reprendre dans ses prédictions) : lecteurs du deb en service `60f25f5c` ou `f66bbeb2` hors
résultats : `s6a.sh`, `s6b.sh`, `s5.sh`, `s4d2.sh`, `s4d3.sh`, `lecture-u13.sh` (06) ; `g7-etat.sh` et les scripts du VEX de la
07a (`vex/sample-app-deb-60f25f5c.json`) ; `o4.sh` de la 09 ; `paquets.sh` de la 13a ; `rejeu-entrees.sh`. Comme l'a montré la 07c,
`fraicheur-scan` et `entrees-scan` sur sc-stockage ont leur propre cible, à basculer avec le CronJob `scan/scan-sample-app-deb`.
Relevé des KPI (`20-kpi/releve/dates-git.tsv`) à réécrire puis reposer sur sc-stockage (accord) : 5 épingles non relevées pour
`734e2abd`. Correction de forme : deux `rm` sur une expansion de variable (`deb-go.sh`, `fermeture-go.sh`) remplacés après les
mesures par un `find` à racine littérale, même effet.

## Décision (note de 2026-11-26T22:06:52Z) : bascule des déclencheurs à l'étape 7

Décision du propriétaire « À l'étape 7 », verbatim, sur la question « Quand basculer les déclencheurs deb sur la nouvelle pipeline
517161f1 ? » (recommandation du conseiller). La bascule (TriggerTemplate `declencheurs/sample-app-deb` vers
`sample-app-deb@517161f1`, puis purge du PipelineRun `sample-app-deb-6391fd43…` et passage du rattrapage, chacun sur accord) se fait
à l'étape 7, avec la cible du CronJob `scan/scan-sample-app-deb`, de `fraicheur-scan` et d'`entrees-scan`. D'ici là, un push sur
Forgejo reconstruirait le deb 1.0.0-2 (réserve acceptée). Suite : étape 7, préparée à sec.

## Additif (note de 2026-11-26T22:40:00Z) : étape 7 à sec, OpenPGP et scan

**Constat (lecture anonyme de Zot)** : aucun dépôt `signes/**` dans le Zot en service (`signes/sample-app-deb` : `NAME_UNKNOWN`).
Seule l'absence est mesurée. La cause est déduite, non mesurée : `rejeu.sh` (08) ne rejoue pas la 09, et le rejeu de zéro du
23/11 a recréé Zot et OpenBao. L'état de la clé Transit `lien`, de la politique `lien-signature` et du compte `poc-lien` n'est
pas mesuré. Le deb en service `60f25f5c` n'a donc plus de copie signée ni d'attestation de lien dans Zot.

**Variante d'O4** ([`openpgp-go.sh`](openpgp-go.sh), [`openpgp-interne.sh`](openpgp-interne.sh), [prédictions](resultats/openpgp-go-predictions.md)) :
copie d'`o4.sh` et d'`o4-interne.sh` de la 09, qui ne sont pas modifiés (65 et 2 lignes d'écart, au journal). Le deb est tiré
de Zot par digest (`734e2abd`, couche unique, deb `7d39e428`). [Préalables](resultats/openpgp-go-prealables.log) et
[répétition à clé jetable](resultats/openpgp-go-repetition.log) **conformes** (hôte seul, sans réseau) : 66 lignes OK, 0 KO ;
strophe `sample-app 1.0.0-3`, apt de la racine et de l'amorce accepte le dépôt et refuse les sept témoins, par sqv ; deb
téléchargé égal à `7d39e428`. Dossiers de la répétition effacés (clé jetable comprise). La signature par la clé du PoC
(`signer`) attend un accord nommé. La publication dans `signes/**` et l'attestation de lien (O5) ne sont pas dans ce script.

**Scan** ([`scan-go.sh`](scan-go.sh), [prédictions](resultats/scan-go-predictions.md)), dans cet ordre : `sec` (lecture),
`cible` (CronJob et Job du scanner, accord nommé), `fraicheur` (sc-stockage, ssh et sudo, accord nommé), puis `entrees-scan.sh`
pose et verif de la 07a. Prédit : 5 vulnérabilités chi, 0 KEV, 0 écartée. Déclencheurs, VEX et lecteurs : à écrire ensuite.

## Décision (note de 2026-11-26T22:46:21Z) : périmètre OpenPGP de l'étape 7

Décision du propriétaire « Chaîne complète », verbatim, sur la question « Quel périmètre pour la signature OpenPGP du deb neuf ? »
(options : « Hôte seul », recommandée par le conseiller ; « Chaîne complète »). Le deb neuf passe par O4 (dépôt apt signé par la
clé du PoC, sur l'hôte) **et** O5 (copie et dépôt apt publiés dans `signes/**` par `poc-lien`, attestations de lien signées par
la clé Transit `lien`). Conséquences connues : la clé `lien` est à recréer dans l'OpenBao en service (changement de
configuration, accord nommé) ; les écritures dans `signes/**` sont définitives (`poc-lien` ne peut rien supprimer) ;
`o5-signes.sh` refuse les écritures dans Zot de 23:30 à 08:00 UTC. Chaque geste garde son accord nommé (signature O4, OpenBao,
écritures dans Zot, attestation). Suite : variante d'O5 écrite à sec.

## Additif (note de 2026-11-26T22:50:26Z) : lectures avant la variante d'O5 (avis du conseiller)

- **Clé publique de Chains** : `08-trust-plane/resultats/chains-cle-publique.pem` vaut `b446c5ff…` (commit `ec784132` du rejeu,
  23/11) ; le témoin de `chains()` d'`o5-signes.sh`, lu dans `m4c-provenance.log` (05), vaut `1e7b2a03…`. Lancée telle quelle,
  l'O5 de la 09 refuserait. La variante prendra pour témoin le fichier de `ec784132`, celui qui a vérifié les 4 enveloppes de
  `734e2abd` à l'étape 6 (`construction-go-provenance.log`).
- **Fenêtre 23:30-08:00 d'`o5-signes.sh`** (mesure de M1b à 00:01) : aucun CronJob du cluster à 00:01 (relevé : rattrapage,
  rattrapage-deb, horodatage chaque minute ; scans à 09:30 et 11:15). Les timers des VM ne sont pas lus (ssh = accord). La garde
  reste en place ; la lever est un choix du propriétaire.
- **Comptes de la 09 à reprendre en prédiction** (`o5-signes-verifier.log`) : deb 17 contrôles, dépôt apt 23.
- **Forme retenue** : copies d'`o5-openbao.sh` et d'`o5-signes.sh` (diff au journal, bancs de la 09 rejoués avant tout
  accord) ; modules Python de la 09 importés, seules les données changent (attendus, fichiers, nom du deb), cas `deb` et
  `depot-apt` seuls ; `essai_attest` non rejoué (écritures définitives). Secret `lien` et clé publique dans la 07d (dossier de
  secrets neuf, jamais lu) ; contrôle final des clés Transit « avant + lien » (`vex` existe désormais) ; échéance du secret
  relue dans son journal. Le relevé d'OpenBao emploie le jeton root de `08/secrets`.
- **Ordre des accords** : signature O4 (ses lignes `produits :` et `outils :` nourrissent les valeurs attendues d'O5), puis
  relevé et clé `lien`, politique et accès, publication des deux objets, les deux attestations.
- **Réserve** : le rpm, le dépôt rpm et l'ancien deb restent absents de `signes/**` ; la 07d ne republie que le deb neuf et son
  dépôt apt.
- `scan-go.sh` : en-tête corrigé (retour arrière sans `resourceVersion`), code inchangé.

## Additif (note de 2026-11-26T22:51:31Z) : signature O4 du deb neuf faite (accord)

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu la signature O4 du deb neuf par la clé du PoC ? ».
[`openpgp-go.sh signer`](resultats/openpgp-go-signer.log), lancé à 22:51:10Z sur `da3177cb`, script inchangé depuis la
répétition (`2f5563bf…`) : **conforme à PS1-PS4**, 63 lignes OK, 0 KO ; clé `C0658591BCF03A86`, SHA-512 (condensat 10) ; strophe
unique portant `7d39e428` ; apt de la racine (3.0.3) et de l'amorce (3.0.4) accepte le dépôt et refuse les sept témoins, par sqv ;
deb téléchargé égal à `7d39e428` dans les quatre cas ; deb inchangé (D1 a) ; aucun en-tête de clé privée. Dépôt signé et clé
publique gardés dans `07d/openpgp-go/signer/` pour O5 ; dossiers de vérification jetables effacés. Rien n'est encore dans Zot.
L'accord ne portait que sur la signature : `scan-go.sh cible` reste sans accord. Suite : variante d'O5 à sec.

## Additif (note de 2026-11-26T22:54:27Z) : variante d'O5, partie OpenBao, banc tenu

[`openbao-lien-go.sh`](openbao-lien-go.sh) (copie d'`o5-openbao.sh`, 49 lignes d'écart) et
[`openbao-lien-go-banc.sh`](openbao-lien-go-banc.sh) (copie d'`o5-openbao-banc.sh`, 30 lignes, cas nominaux avec la clé `vex`) ;
[prédictions](resultats/openbao-lien-go-predictions.md). [Banc](resultats/openbao-lien-go-banc.log) **conforme** : 33 OK, 0 KO,
comme celui de la 09 ; le contrôle final « clés d'avant, inchangées » et l'échéance du secret jouent. Dossier du banc effacé. Toutes
les étapes réelles exigent un accord nommé (le relevé emploie le jeton root de `08/secrets`). Reste à écrire à sec : la partie
Zot (publication et attestations, copie d'`o5-signes.sh` et données de la 07d pour les modules Python de la 09) et son banc.

## Additif (note de 2026-11-26T22:55:43Z) : clé Transit `lien` créée dans l'OpenBao en service (accord)

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu le relevé d'OpenBao et la création de la clé
Transit lien ? ». [Relevé](resultats/openbao-lien-go-releve.log) (22:55:19Z) **conforme à R1-R2** : OpenBao 2.7.2 initialisé et
descellé ; clés `chains`, `scanner`, `tsa`, `vex` (ecdsa-p256, version 1, non exportables) ; `lien` absente.
[Création](resultats/openbao-lien-go-cle_lien.log) (22:55:29Z) **conforme à C1** : `transit/keys/lien` ecdsa-p256, non exportable,
sans sauvegarde en clair, non supprimable, version 1 ; clé publique archivée
[`resultats/lien-cle-publique.pem`](resultats/lien-cle-publique.pem) (SPKI sha256 `b253b5ca…`, autre que `42529342…` de la 09) ;
seule différence : `lien` ajoutée. 0 KO ; K3 et K4 tenus. Réserve : la création ne laisse de trace que dans ce journal et dans
OpenBao (audit d'OpenBao non relu). Suite : partie Zot d'O5 à sec et son banc ; puis accès (politique et secret, accord).

## Additif (note de 2026-11-26T23:00:31Z) : variante d'O5, partie Zot, banc tenu au troisième passage ; construire faite

[`signes-go.sh`](signes-go.sh) (copie d'`o5-signes.sh`, 133 lignes d'écart : cas `deb` et `depot-apt`, témoin de Chains de
`ec784132`, secret et clé `lien` de la 07d, `essai_attest` retiré), [`lien-go.py`](lien-go.py) (importe `o5-signes.py` et
`o5-lien.py` de la 09 tels quels ; seules les données changent), [`signes-go-banc.sh`](signes-go-banc.sh) ;
[prédictions](resultats/signes-go-predictions.md), qui déclarent un essai à sec de `lien-go.py` fait avant elles.

**Banc** : [premier passage](resultats/signes-go-banc-premier-passage.log) et [deuxième](resultats/signes-go-banc-deuxieme-passage.log)
à 23 OK, 1 KO chacun : **erreurs d'adaptation du banc**, pas du script (deux comptes laissés à 4 sur la vérification de
`publier`, « relu en anonyme » puis « aucun tag », alors qu'il n'y a plus que deux objets ; les journaux montrent les deux objets
poussés, relus et sans tag). [Troisième passage](resultats/signes-go-banc.log) **conforme à B1** : 24 OK, 0 KO ; contrôle
indépendant deb 17 contrôles, dépôt apt 23, comme la 09. Incident de forme : un `pkill -f` sur le motif de la redirection du
banc a arrêté ma propre commande (son texte contenait le motif) ; aucun effet hors de cette commande, le banc a été relancé.

**construire** ([journal](resultats/signes-go-construire.log)) **conforme à C1** : layout `depot-apt` `sha256:9764a8ad…`,
6 membres, aucun de trop, seconde construction égale. Dossier gardé pour publier et attester.

**Suite** : `openbao-lien-go.sh acces_lien` (politique et secret de 72 h, accord), puis `publier` et `attester` (accords), que
`signes-go.sh` refuse de 23:30 à 08:00 UTC.

## Additif (note de 2026-11-26T23:04:36Z) : accès lien créé (accord)

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu l'accès lien : politique lien-signature et secret
borné de 72 h ? ». [`openbao-lien-go.sh acces_lien`](resultats/openbao-lien-go-acces_lien.log) **conforme à A1-A4**, 0 KO :
politique `lien-signature` absente avant, écrite, relue égale au fichier de la 09 ; secret de service orphelin, `lien-signature`
seule, 72 h, non renouvelable, nom `brique07d-lien`, écrit dans `07d/secrets` (0600) ; **échéance au plus tard le
2026-11-29T23:04:16Z** ; onze essais conformes ; signature vérifiée par openssl avec la clé archivée, témoin refusé ; seule
politique ajoutée ; clés Transit inchangées ; K3, K4, K5 tenus. Dossier d'essai effacé. Relevé en passant : l'OpenBao en service
porte une politique `nix-signature` (travail Nix d'une autre session), non lue ici. Suite : `signes-go.sh publier` puis
`attester` (accords), refusés de 23:30 à 08:00 UTC.

## Additif (note de 2026-11-26T23:05:43Z) : deb neuf et dépôt apt publiés dans `signes/**` (accord)

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu la publication du deb neuf et de son dépôt apt
dans signes/** ? ». [`signes-go.sh publier`](resultats/signes-go-publier.log) (23:05 UTC) **conforme à P1-P2**, 0 KO : `poc-lien`
accepté par le Zot recréé ; deb tiré en anonyme et contrôlé ; `signes/sample-app-deb@sha256:734e2abd…` (copie du manifeste non
signé) et `signes/depot-apt@sha256:9764a8ad…` poussés, relus en anonyme, sans tag ; K3, K5, K6 tenus. Écritures définitives
(`poc-lien` ne peut rien supprimer). Dossier de l'étape effacé. Suite : `attester` (accord), puis `verifier`.

## Additif (note de 2026-11-26T23:07:05Z) : attestations de lien signées et vérifiées (accord) ; OpenPGP de l'étape 7 fait

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu les deux attestations de lien, signées par
hashivault://lien ? ». [`signes-go.sh attester`](resultats/signes-go-attester.log) (23:06 UTC) **conforme à A1-A3**, 0 KO :
échéance du secret relue au journal ; SPKI `b253b5ca…` ; clé publique de Chains égale au fichier de `ec784132` ; provenance de
Chains de `734e2abd` : 4 enveloppes, SLSA v1 ; deux prédicats ACCEPTÉ avant signature ; deux `cosign attest --key
hashivault://lien` code 0 ; une attestation de lien par objet ; redirection fermée ; K3, K5, K6 tenus.
[`signes-go.sh verifier`](resultats/signes-go-verifier.log) (anonyme, sans secret) **conforme à V1-V2** : `cosign
verify-attestation` avec la clé archivée accepte une enveloppe par objet ; contrôle indépendant ACCEPTÉ, **deb 17 contrôles, dépôt
apt 23**, comme la 09 ; clé jetable refusée deux fois. Énoncés et prédicats archivés (`signes-go-enonce-*.json`,
`signes-go-predicat-*.json`), sans adresse électronique (grep). Dossiers de travail effacés.

**Pièce OpenPGP de l'étape 7 faite** (décision « Chaîne complète ») : deb `7d39e428` signé par le dépôt apt (O4, clé du PoC),
copie et dépôt publiés dans `signes/**`, attestations de lien signées par la clé Transit `lien` et vérifiées. Réserves : la porte
ne juge pas l'attestation de lien (09) ; jetons d'horodatage des attestations non vérifiés (09) ; le rpm, le dépôt rpm et l'ancien
deb restent absents de `signes/**` ; `essai_attest` non rejoué ; secret `lien` laissé jusqu'à son échéance (2026-11-29T23:04:16Z).
Reste de l'étape 7 : scan (accord de `scan-go.sh cible` non donné), fraîcheur, déclencheurs, VEX, lecteurs.

## Additif (note de 2026-11-26T23:10:20Z) : CronJob de scan porté sur le deb neuf, scan fait (accord)

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu scan-go.sh cible : CronJob vers 734e2abd et un
Job du scanner ? ». [`scan-go.sh cible`](resultats/scan-go-cible.log) **conforme à C4-C7**, 0 écart : CronJob
`scan/scan-sample-app-deb` remplacé (seules les trois `IMAGE` changent, `60f25f5c` → `734e2abd`) ; Job manuel
`scan-sample-app-deb-07d-230749` réussi (23:07:49Z à 23:10:01Z) ; `VEX|0 énoncé(s) vérifié(s)` (aucun VEX pour ce digest) ;
**`SCAN|…/builds/sample-app-deb@sha256:734e2abd…, 5 vulnérabilités, 0 KEV, 0 écartée(s) par un VEX`** ; scan publié
(`builds/scan/sample-app-deb@sha256:8c5af298…`, referrer de `734e2abd`, créé à 23:09:56Z). Élément du seuil « scanné par le
CronJob sans entrée `stdlib@1.24.4` » : tenu sur le compte (5 = les 5 chi de l'hôte) ; la liste des entrées sera lue avec le VEX.
Le calendrier (`15 11 * * *`) prendra ce digest au prochain passage. Retour arrière possible par `avant.json` (sans
`resourceVersion`). Réserve : le `kubectl replace` ne laisse aucune trace dans Loki ; le Job, si. Entre maintenant et la pose de
`fraicheur-scan`, l'âge du scan du deb vu par Grafana suit encore `60f25f5c`. Suite : `scan-go.sh fraicheur` (sc-stockage, accord),
puis `entrees-scan.sh pose` et `verif`.

## Additif (note de 2026-11-26T23:13:06Z) : fraicheur-scan et entrees-scan portés sur le deb neuf (accord) ; relevé Grafana de l'étape 7

Accord du propriétaire « J'autorise », verbatim, sur la question « Autorises-tu la bascule de fraicheur-scan et d'entrees-scan sur
sc-stockage (ssh, sudo) ? ».
- [`scan-go.sh fraicheur`](resultats/scan-go-fraicheur.log) **conforme à F0-F4**, 0 écart : drop-in en place égal à celui de la
  07c (`43101977…`) ; une ligne changée (digest du deb) ; drop-in installé `b00d83b5…` ; `SCANS` = `sample-app@f5e6bcb0`,
  `sample-app-deb@734e2abd` ; passage `success`, timer actif ; horodatage du deb = dernier scan de `734e2abd` (23:09:56Z).
- [`entrees-scan.sh pose`](resultats/entrees-scan-pose.log) (07a) **conforme à E1** : deux artefacts, script `9a43286a…`, passage
  `success`, timer actif ; 44 séries ; deb : Medium 3, Unknown 2, 0 écartée par un VEX, 5 avec correctif.
- [`entrees-scan.sh verif`](resultats/entrees-scan-verif.log) **conforme à E2** : séries de Prometheus = jq pour les deux dépôts ;
  Loki : 5 lignes du deb pour ce scan, 0 document VEX ; `sample-app` inchangé.

[Relevé Grafana](resultats/releve-grafana-etape7.log) ([script](releve-grafana-etape7.sh), copie de celui de l'étape 6) :
**aucune alerte active** ; Loki voit le Job de scan (Events et journal), les écritures dans `signes/sample-app-deb` (47 lignes),
`signes/depot-apt` (45) et `poc-lien` (68) dans le journal de sc-stockage, `fraicheur-scan` et `entrees-scan`. **Réserves** :
aucune ligne pour `transit/keys/lien` ni `lien-signature` (l'audit d'OpenBao n'est pas collecté : la création de la clé et de
l'accès n'est consultable que dans git et les journaux de la 07d) ; aucune trace du `kubectl replace` du CronJob (pas d'audit de
l'API) ; disque des nœuds par le kubelet non lu (requête vide).

**Étape 7, fait** : OpenPGP (O4 et O5), scan du deb neuf par le CronJob (5 chi, 0 KEV), fraîcheur et entrées du scan. **Reste** :
bascule des déclencheurs (TriggerTemplate, purge du PipelineRun `sample-app-deb-6391fd43…`, rattrapage), VEX des 5 entrées chi,
lecteurs de l'ancien deb à classer. Tous à préparer à sec.

**Additif du 2026-11-27T08:32:07Z : bascule des déclencheurs préparée, partie à sec tenue.** [Script](declencheurs-go.sh) écrit à sec sur le modèle
de `s4d3.sh` de la 06, qui n'est pas modifié ; [prédictions](resultats/declencheurs-go-predictions.md) commitées avant tout lancement
(900d31f6). Seul le document TriggerTemplate de `declencheur.yaml` de la 06 est appliqué : le fichier porte aussi le CronJob en
`suspend: true` et le RBAC, qui ne sont pas touchés. Sur avis du conseiller : purge sous CronJob `rattrapage-deb` suspendu (sinon
course avec `purger_pr`, qui supprime le PipelineRun avant ses TaskRuns), ancien PipelineRun archivé dans git avant la purge, garde
horaire 23:00-08:00 UTC, arrêt sans re-pointer si l'artefact reconstruit n'est pas `734e2abd`, deux accords séparés (gabarit, puis
reconstruction).
[`sec`](resultats/declencheurs-go-sec.log) : **0 écart**. Le témoin (`declencheur.yaml` rendu avec `ed471138`) est égal au gabarit en
service. Le rendu avec `517161f1` ne change que la ligne du bundle, dans le fichier comme au `kubectl diff` côté serveur (plus
`generation` 1 → 2). Le PipelineRun du gabarit neuf est admis à blanc au nom de `el-forgejo` et de `rattrapage-deb`, avec une spec
égale à celle de `s6-07d-deb-1` et égale à celle du PipelineRun en service, au bundle près. Le tag `07d` vaut `517161f1`, la tête est
`6391fd43…`, le rattrapage répond `PRESENT`, et les enveloppes sont au nombre de 4 sur `734e2abd` et de 8 sur `60f25f5c`.
**Défaut du script trouvé par ce passage** : `kubectl get -o json` masque les `managedFields`. La ligne d'information sur les
gestionnaires était vide (erreur de jq), et la mesure G1 de l'étape `gabarit` aurait donné un faux écart. Corrigé par
`--show-managed-fields` dans `tt_service`, puis [`sec` repassé](resultats/declencheurs-go-sec-2.log) avec le script corrigé, non
encore commité (l'en-tête porte 900d31f6) : 0 écart, gestionnaire `kubectl`. Le premier journal est gardé.
**Reste** : `gabarit` (accord nommé), puis `reconstruire` (accord nommé : cluster, écritures dans le vrai Zot par `publier-image` et
Chains, ssh et sudo sur sc-confiance pour l'audit de l'API).

**Additif du 2026-11-27T08:35:29Z : gabarit des déclencheurs porté sur `517161f1` (accord « J'autorise »).**
[`gabarit`](resultats/declencheurs-go-gabarit.log) : **0 écart, conforme aux prédictions**. L'objet en service est sauvé dans
`~/.cache/supply-chain-poc/07d/declencheurs-go/avant.json` (sha256 `eb7fab5fac5a…`), pour un retour arrière par `retour`. Le
TriggerTemplate a été appliqué côté serveur à 08:34:12Z. Bundle `517161f1`, `generation` 1 → 2, gestionnaire `kubectl` seul. Face à
`avant.json`, seule la ligne du bundle change ; étiquettes et annotations sont inchangées. Le Trigger `sample-app-deb-push` vise
toujours `sample-app-deb`. Le passage suivant du rattrapage (`rattrapage-deb-29929475`) répond `PRESENT` sans création, l'UID de
`sample-app-deb-6391fd43…` est inchangé, et aucun PipelineRun n'a été créé dans `builds`. Depuis ce passage, une livraison de Forgejo
pour un commit neuf construirait avec la pipeline de la 07d. **Réserve** : le changement ne laisse aucune trace dans Loki (pas d'audit
de l'API) ; il n'est consultable que dans ce journal et dans git. **Reste** : `reconstruire` (accord nommé), VEX des 5 entrées chi,
lecteurs de l'ancien deb.

**Additif du 2026-11-27T09:02:07Z : deb reconstruit par le rattrapage depuis le gabarit neuf (accord « J'autorise »).**
[`reconstruire`](resultats/declencheurs-go-reconstruire.log) : **0 écart, conforme aux prédictions.**
- **Archive et purge** : l'ancien PipelineRun (UID `180ff2fd…`, bundle `ed471138`, artefact `60f25f5c`, 3 TaskRuns) a été
  [archivé](resultats/declencheurs-go-ancien-pr.json) (aucun motif jeton|token), puis purgé sous CronJob `rattrapage-deb` suspendu.
  Il ne reste ni TaskRun ni pod ; le CronJob a été repris à 08:36:58Z.
- **Reconstruction** : le rattrapage a recréé le PipelineRun à 08:37:03Z (`CREE|…`, UID neuf `9d20986c…`, origine `rattrapage`).
  Résultat `True|Succeeded`, bundle `517161f1`, spec égale à celle de `s6-07d-deb-1`, TaskRuns 3/3, `construire` sous Kata sur
  sc-build. Artefact **`734e2abd`**, le digest prédit (troisième construction identique).
- **Signatures et audit** : le PipelineRun et ses trois TaskRuns sont signés par Chains. L'audit de l'API compte une création,
  `declencheurs:rattrapage-deb 201`. Enveloppes **4 → 6** sur `734e2abd`, 8 → 8 sur `60f25f5c`. Le passage suivant répond
  `PRESENT`, et le CronJob n'est pas suspendu.
- **Durée** : 20 min 25 s (08:37:03 → 08:57:28Z), dont 19 min 33 s pour l'étape `construire`, contre 7 min 02 s pour
  `s6-07d-deb-1` (21:25:23 → 21:32:25Z le 26/11). **Cause probable, non prouvée** : la charge de l'hôte. Sa moyenne sur 15 min valait
  21,15 juste après la fin, avec une compilation `lto1`/`make` d'un autre processus. La charge pendant les deux constructions de la
  07d n'a pas été relevée.

Relevé Grafana ([premier passage](resultats/releve-grafana-declencheurs.log), [après l'exportateur](resultats/releve-grafana-declencheurs-2.log),
[script](releve-grafana-declencheurs.sh), copie de celui de l'étape 7) :
- **Alertes** : aucune alerte active. `kpi_signatures_refusees` vaut 0 sur les 25 séries.
- **KPI** : `kpi_provenances_pipelinerun` de `734e2abd` passe **de 2 à 3** au passage de l'exportateur qui suit la construction,
  comme prédit ; celui de `60f25f5c` reste à 4.
- **Loki** : les Events des pods du PipelineRun y sont (58 lignes).
- **Réserve** : la suspension et la reprise du CronJob, la purge et le gabarit n'y laissent aucune trace. Les 9 lignes
  `cronjobs`/`rattrapage-deb` du second passage sont les journaux des requêtes de ce relevé lui-même, lus pour le vérifier.

**Déclencheurs, fait** : les deux chemins visent `517161f1`. **Reste à l'étape 7** : VEX des 5 entrées chi, lecteurs de l'ancien deb.
Réserves : chemin du webhook non exercé (admis à blanc seulement), porte non rejouée sur la provenance du rattrapage, rejeu de zéro
ramenant `ed471138` et `60f25f5c`.

### VEX des 5 entrées chi du deb `734e2abd`, à sec (note de 2026-11-27T09:20:46Z)

Modèle : le VEX chi de l'image `f5e6bcb0` (07c, étape 6), texte validé et signé par le propriétaire le 24/11 ; le VEX de
l'ancien deb n'est pas repris. Prédictions datées : [`vex-go-predictions.md`](resultats/vex-go-predictions.md).

- **(a) mesure du binaire** ([`vex-go-binaire.sh`](vex-go-binaire.sh), copie de `vex-binaire.sh` de la 07c, diff au
  [journal](resultats/vex-go-binaire.log)) : **28 cas, 0 écart**. Scan en vigueur du 2026-11-26T23:09:52Z : 5 entrées chi,
  aucune autre, alias inchangés depuis le 24/11. Deb `7d39e428…`, binaire `ce1a6502…`, go1.26.11, seul module lié chi v5.2.3,
  seul paquet lié le paquet racine ; 7 fichiers sources de chi (forme `chi/v5@v5.2.3/x.go`, témoin `mux.go` présent) ;
  0 trace de `middleware`, `RealIP`, `ClientIPFromXFF`, `GetClientIP`, `RedirectSlashes`. Gabarit gardé
  ([`vex-go-binaire-gabarit.json`](resultats/vex-go-binaire-gabarit.json)).
- **(b) brouillon de la session, non validé** :
  [`07a-sbom-grype/vex/sample-app-deb-734e2abd.json`](../07a-sbom-grype/vex/sample-app-deb-734e2abd.json), sha256
  `aabc0764a09e4ac7`. Gabarit à l'octet près ; justification et impact de `f5e6bcb0`, seuls changent le binaire, l'artefact et
  le journal cité. `author` et horodatages vides.
- **(c) verdict de `verifier`** ([`vex-go-brouillon-verif.sh`](vex-go-brouillon-verif.sh), copie de celui de la 07c,
  [journal](resultats/vex-go-brouillon-verif.log)) : **7 cas, 0 écart**. Tel quel refusé ; copie témoin acceptée (5 énoncés,
  5 échéances) ; aucun VEX publié sur `734e2abd`.
- **(d) fiches OSV** ([`vex-go-osv.sh`](vex-go-osv.sh)) : écrit, non lancé. Il interroge api.osv.dev (hors du PoC) : accord
  du propriétaire demandé. 12 cas prédits.

**Rien n'est signé.** Suite : fiches OSV (accord), validation du brouillon et de l'auteur par le propriétaire, préalables de
`piece8-signer.sh`, signature sur accord nommé, scan après le VEX. Puis lecteurs de l'ancien deb.

### Lecteurs de l'ancien deb (`60f25f5c`, fichier `f66bbeb2`), tri à sec (note de 2026-11-27T09:22:33Z)

Relevé par `git grep` hors `resultats/`, `*.md`, `*.json` et `*.patch`, appelants relevés de même ; aucun script modifié.
La 07d elle-même n'est pas comptée : ses mentions de `60f25f5c` sont des témoins de l'ancien état (avant/après).

| Classe | Scripts | Ce qu'ils lisent | Effet |
|---|---|---|---|
| **Chemin du rejeu de zéro** (`08-trust-plane/rejeu.sh`, l. 122 et 235-266) | `rejeu-entrees.sh` (garder, replacer), `s4d.sh` (prealables, reseau, taches, pipeline), `s4d3.sh` (deployer, chemins, porte), `s6a.sh` (periodique, fraicheur, grafana, porte), `s6b.sh` (pousser_vsa, lire_vsa) | deb `f66bbeb2` de S3 (06), digest `60f25f5c`, cible du CronJob de scan, VSA du deb | un rejeu de zéro reconstruirait l'ancienne chaîne (pipeline `ed471138`, deb `60f25f5c`) et y remettrait scan, fraîcheur et VSA : réserve connue, à traiter avec le rejeu de la 10 (étape 9) |
| **Contrôle en service** | `20-kpi/releve-zot.sh` (l. 107 et 110) | VSA et VEX de `60f25f5c`, qui restent publiés | encore vrai ; ne voit pas `734e2abd` : à compléter après la VSA et le VEX du deb neuf |
| **Relevé d'état périmé** | `07a-sbom-grype/g7-etat.sh` (l. 32, « sujet du CronJob scan-sample-app-deb ») | `60f25f5c` comme cible du scan | faux depuis la bascule du 26/11 (cible `734e2abd`) ; aucun appelant ni timer ; à corriger avant son prochain usage |
| **Prévu ailleurs** | `13a-licences/paquets.sh` (l. 45), `08-trust-plane/politique/porte/taches.yml` (l. 110, commentaire) | `f66bbeb2` ; entrée de liste revue du deb en service | étape 8 (13a) ; clôture de la 07d (déjà noté dans le fichier) |
| **Historique, résultats archivés** | `s4d2.sh` (exclu du rejeu, l. 233), `s5.sh` (modèle cité par `m5.sh` et `m1b-r1r8.sh`, pas appelé), `lecture-u13.sh` ; `o4.sh`, `o5-signes.sh`, `o5-zot.sh`, `o6-porte-banc.sh` (09, dont la 07d a des copies à ses valeurs) ; `07c/bascule-scans.sh` (bascule passée) ; `08/essais/chains-v0300/lecteurs.py` (essai) | valeurs du moment de leur mesure | aucun : ne pas les relancer sans réécrire leurs constantes |

**Conséquence** : seule la première classe touche la suite (rejeu de zéro, étape 9) ; `releve-zot.sh` sera complété après la
signature du VEX neuf ; `g7-etat.sh` reste faux tant qu'il n'est pas corrigé. Aucun lecteur vivant ne casse aujourd'hui.

**Complément du tri, sur avis du conseiller** (note de 2026-11-27T09:25:42Z) : la note précédente affirmait plus qu'elle n'avait lu.
- **Appelants relus en entier** : `s4d2.sh` n'est cité par `s6b.sh` (l. 121) et `revision-correctif-7.patch` qu'en
  commentaire, et par `s4d3.sh` (l. 349) dans un `echo` ; `s5.sh` n'est cité par `m5.sh` et `m1b-r1r8.sh` de la 05 qu'en
  commentaire (« Modèle : s5.sh de la 06 »). Les deux restent historiques.
- **Lignes de la 07d affichées** : `banc-pod.sh` (témoin du banc), `deb-go.sh` et `porte-go.sh` (deb en service comparé),
  `declencheurs-go.sh` et `scan-go.sh` (état avant la bascule), `releve-grafana-declencheurs.sh` (KPI des deux digests),
  `scan-hote.sh` et `signes-go.sh` (commentaires). Ce sont bien des témoins ou des états d'avant.
- **Hors du premier motif** :
  - un seul `*.json` hors résultats, `07a-sbom-grype/vex/sample-app-deb-60f25f5c.json`, document signé et publié du 24/11
    (pièce gardée) ;
  - les 4 `.patch` qui citent l'ancien deb (`revision-correctif-6`, `revision-epinglage-1b`, `-3`, `-4`) ne sont appelés
    par aucun script, et `rejeu.sh` n'applique aucun patch ; `s6a.sh` n'applique que les siens (`s6a-*.patch`) ;
  - scripts de `resultats/` : `06-deb-sbuild/resultats/rejeu-entrees-banc.sh` (banc) et, dans la 07a, `deb-preuves.sh`,
    `deb-brouillon-verif.sh`, `deb-apres-scan.sh`, `deb-tri.sh`, `vex-gabarit-banc.sh`, `vex-gabarit-zot.sh`,
    `07b-t3-banc.sh` : les scripts du VEX de l'ancien deb et leurs bancs, historiques.
- **Mesure, et non plus lecture du code seule** : lecture anonyme de Zot à 09:25:21Z ; `builds/vex/sample-app-deb` a un
  referrer de `60f25f5c` (`44f86e53`) et `builds/vsa/sample-app-deb` un aussi (`97b4100d`). Les deux cas de
  `releve-zot.sh` (l. 107 et 110) portent donc sur des objets présents ; le script lui-même n'a pas été relancé.
- **Formulation corrigée** : « aucun lecteur vivant ne casse aujourd'hui » se lit « d'après le code et la présence relue
  dans Zot ; aucun de ces scripts n'a été rejoué ».

**(d) fiches OSV, fait** (note de 2026-11-27T09:29:39Z ; accord « J'autorise ») : [journal](resultats/vex-go-osv.log), **12 cas, 0 écart**.
Les 5 fiches soutiennent les énoncés du brouillon : imports seulement dans `chi/v5/middleware`, symbole de chaque énoncé
cité par sa fiche. Les trois fiches GHSA ont changé d'empreinte depuis le 24/11 sans changer de date de modification
(différence non lue). **Reste** : validation du brouillon `aabc0764` et de l'auteur par le propriétaire (avec la question de
la formulation « fichier sha256 ce1a6502… », qui désigne le binaire), préalables de `piece8-signer.sh`, signature sur accord
nommé, scan après le VEX.

**Sur avis du conseiller** (note de 2026-11-27T09:33:39Z) : la note de (d) disait plus que la mesure. Le relevé OSV montre seulement que le
symbole est nommé par la fiche ; pour `GHSA-j6qf` et `GHSA-mqqf`, la fiche ne liste que la racine `chi/v5` comme paquet
affecté. **(e)** [`vex-go-sources.sh`](vex-go-sources.sh), lecture locale du paquet racine de chi v5.2.3 vendu (cache de
la 08, sans réseau), [journal](resultats/vex-go-sources.log) : **11 cas, 0 écart**. Aucun des quatre symboles n'est dans le
paquet racine ; le README les range sous `chi/middleware` (`RealIP`, `RedirectSlashes`). Non vérifié : l'existence de
`ClientIPFromXFF` et `GetClientIP` en v5.2.3 (il faudrait télécharger les sources de `middleware`). **Brouillon corrigé** :
« Le binaire /usr/bin/sample-app (sha256 ce1a6502…, Go 1.26.11) du paquet sample-app_1.0.0-3_amd64.deb de l'artefact … »,
sha256 `189a268d5d0b9fc4` ; verdict repassé ([journal](resultats/vex-go-brouillon-verif-2.log)) : **7 cas, 0 écart**.
**En attente du propriétaire** : validation du brouillon `189a268d` et de l'auteur. Rien n'est signé.

**Validation et préalables** (note de 2026-11-27T09:35:27Z) : brouillon validé par le propriétaire (« Oui, je valide »), auteur inscrit
(seul champ écrit, sha256 `af31a50b025c0597`) ; préalables de `piece8-signer.sh`
([journal](../07a-sbom-grype/resultats/piece8-signer-prealables-sample-app-deb-734e2abd.log)) : **10 cas, 0 écart**, rien
signé. Signature prédite ([`vex-go-predictions.md`](resultats/vex-go-predictions.md), 15 cas) : **en attente de l'accord
nommé du propriétaire**, pour ce document seul.

**VEX signé et publié** (note de 2026-11-27T09:37:34Z ; accord nommé « J'autorise ») : 
[journal](../07a-sbom-grype/resultats/piece8-signer-signer-sample-app-deb-734e2abd.log), **15 cas, 0 écart**.
`builds/vex/sample-app-deb@sha256:575fe339…`, referrer de `734e2abd`, 5 énoncés `not_affected`, échéance
2026-12-27T09:36:37Z ; document du dépôt horodaté. Le VEX `44f86e53` de `60f25f5c` reste publié. **Suite** : effet sur un
passage manuel du scan du deb ([`vex-go-apres-scan.sh`](vex-go-apres-scan.sh), 6 cas prédits, pod dans le cluster : accord à
demander) ; `20-kpi/releve-zot.sh` à compléter pour `734e2abd` (VEX, puis VSA).

**Effet du VEX sur un scan** (note de 2026-11-27T09:45:12Z ; accord « J'autorise ») : [journal](resultats/vex-go-apres-scan.log), **6 cas,
0 écart**. Passage manuel du CronJob du deb : 5 vulnérabilités, 0 KEV, **5 écartées par un VEX** ; scan publié
(`e0f1363a`) ; visible dans Grafana. **VEX des 5 entrées chi : fait.** Lecteurs de l'ancien deb : triés (plus haut).
**Reste à l'étape 7** : relevé des KPI (`20-kpi/releve/dates-git.tsv` à réécrire puis reposer sur sc-stockage, accord) et
`20-kpi/releve-zot.sh` à compléter pour `734e2abd` (VEX `575fe339` ; VSA à venir avec le rejeu de la 10).


**`releve-zot.sh` complété pour `734e2abd`** (note de 2026-11-27T09:55:21Z) : [prédiction et résultat](../20-kpi/resultats/e1-predictions.md),
[journal](../20-kpi/resultats/e1-releve-zot-3.log), **17 cas, 0 écart**. Quatre cas neufs pour le deb : VEX 1, VSA 0 (à inverser au
rejeu de la 10), au moins un scan, provenance SLSA v1. Le cas « VSA de `f5e6bcb0` » passe de 0 à 1, comme R5 le prévoyait. Le passage
`-2` a raté par ma faute : une espace perdue dans un cas. Son journal est gardé, et la prédiction n'a pas changé.

**Relevé des dates (`20-kpi/releve/dates-git.tsv`), calculé à sec** sans toucher l'arbre (`releve-dates.py verifier` à 09:48:57Z :
« PÉRIMÉ : 7 ligne(s) différente(s) ») :
- **5 pins neufs**, ceux de `734e2abd` : pipeline `517161f1`, builder `627a3614`, fermeture `e47f8719`, tâches `b11c99a9` et
  `fc29f221`. Tous sont présents dans un fichier versionné (YAML signés de `deb/`, `declencheurs-go.sh`, `construction-go.sh`) ;
- **1 ligne changée, qui pose problème** : la pipeline de l'ancien deb, `ed471138`, passe de `non-epingle` à `present`, datée
  2026-11-26T21:10:41Z. Cause : la définition `date_conf` (premier commit qui écrit la valeur hors des résultats, du Markdown et des
  journaux) trouve la constante de comparaison `PIPE06` de `construction-go.sh` (8aad40de) et de `declencheurs-go.sh`. Ces deux
  lignes n'épinglent rien : la 06 avait calculé ce digest à l'exécution (`s4d.sh` l. 487), et git ne l'a jamais porté comme pin.
  Effet sur l'exportateur : pour `60f25f5c`, `kpi_pin_non_epingle` disparaît, remplacé par un `kpi_pin_timestamp_seconds` au
  26/11 ;
- **lecteur qui deviendrait faux** : `20-kpi/essai-rejeu.sh` (l. 29-30) attend exactement 3 lignes `non-epingle`, et le relevé neuf
  n'en a plus que 2.

Le relevé n'est donc **ni réécrit ni posé** : c'est un vrai choix du propriétaire, à faire avant toute demande d'accord pour la pose.


**Additif sur le relevé des dates** (note de 2026-11-27T09:58:21Z, après lecture des usages et de Grafana) :
- **Correction** : la note précédente disait que les deux lignes `PIPE06` « n'épinglent rien ». C'est trop fort.
  - Dans `construction-go.sh`, `PIPE06` ne sert qu'à des comparaisons (l. 142, 146, 314).
  - Dans `declencheurs-go.sh`, il sert aussi à `etape_retour` (l. 292-299). Cette étape réapplique le gabarit sauvé (`avant.json`)
    et vérifie qu'il porte `ed471138`. C'est la cible d'un retour arrière, donc une valeur attendue de configuration.
  - La date relevée (2026-11-26T21:10:41Z) vient pourtant du premier commit : `construction-go.sh` (8aad40de), qui ne fait que
    comparer.
  - Ce digest est en service depuis le 23/11 (`s4d.sh`, calculé à l'exécution). La date est donc tardive, quelle que soit la
    lecture.
- **`517161f1`** (pipeline de `734e2abd`) : `construction-go.sh` l'utilise pour créer le PipelineRun (l. 291, 330). C'est un vrai
  pin, daté du commit qui l'écrit (c8150335), comme les autres.
- **Lecteurs des séries** :
  - le tableau `kpi-supply-chain` lit `kpi_pins_non_releves` dans le panneau 3, « Contrôles de l'exportateur », attendu à 0 ;
  - il lit `kpi_pin_non_epingle` dans le panneau 17, « Dépendances non épinglées » ;
  - il lit `kpi_pin_timestamp_seconds` dans les panneaux 16 et 18 ;
  - aucune alerte (`alertes-kpi.patch`) ne lit les pins.
- **Relu dans Grafana** à 09:58:01Z (auditeur, requête instantanée, lecture seule, sans prédiction : constat) :
  - `kpi_pins_non_releves` vaut 5 pour `734e2abd` et 0 pour les 4 autres sujets. Le panneau 3 est donc **rouge aujourd'hui** ;
  - `kpi_pin_non_epingle` vaut 1 pour `ed471138` (`60f25f5c`), `b8ff5ebb` (`3a7ca1b1`) et `da76d95b` (`f5e6bcb0`).
- **Effet d'une réécriture telle quelle** :
  - le panneau 3 repasse à 0 ;
  - dans le panneau 17, `60f25f5c` passe de 1 à 0 dépendance non épinglée ;
  - dans le panneau 18, une barre apparaît pour `ed471138`, d'environ 13 h à 09:58Z (âge depuis 2026-11-26T21:10:41Z).
- **Au rejeu** : `pose_rejeu` relance `ecrire`. Tant que la définition et les deux scripts restent tels quels, il donnerait la même
  ligne si `60f25f5c` revient.


**Relevé des dates réécrit** (note de 2026-11-27T10:07:19Z) : choix du propriétaire « Garder, avec réserve », verbatim, à 2026-11-27T10:03:25Z.
[Prédictions, réserve et résultats](../20-kpi/resultats/e16-predictions.md) :
- relevé réécrit et commité (`ee6e41de`, 5 clés, 32 pins) ; `ed471138` y est daté du 26/11, avec réserve ;
- `essai-rejeu.sh` attend désormais 2 lignes `non-epingle` : 12 cas, 0 écart ;
- `kpi-pose.sh sec` tenu : seul `dates-git.tsv` diffère de la dernière pose (e15).

**Reste à l'étape 7** : la pose sur sc-stockage (`kpi-pose.sh pose`, sudo sur la VM, accord nommé), puis la lecture des séries par
l'auditeur dans Grafana.


**Relevé posé sur sc-stockage** (note de 2026-11-27T10:14:23Z ; accord nommé « J'autorise la pose », 10:13:06Z) :
[résultats](../20-kpi/resultats/e16-predictions.md). La pose est tenue, et l'auditeur lit dans Grafana, à 10:13:45Z, 0 pin non
relevé pour `734e2abd` (5 avant). `ed471138` est daté avec réserve ; `b8ff5ebb` et `da76d95b` restent non épinglés.
**Étape 7 terminée** : OpenPGP, scan, fraîcheur, entrées, déclencheurs, VEX chi, `releve-zot.sh` et relevé des KPI. Suite : étapes 8
(13a `paquets.sh`, `stdlib`, M5) et 9 (rejeu de la 10, VSA de `734e2abd`).


## Additif (note de 2026-11-27T10:26:01Z) : étape 8 préparée à sec (13a, Go amont), rien lancé

[Prédictions A1 à A4](../13a-licences/resultats/paquets-predictions.md) ; étapes neuves de `paquets.sh` (`deb_amont`, `modules_amont`,
`stdlib_amont`), mode `amont` de `paquets.py`, table [`traductions-go-amont.json`](../13a-licences/traductions-go-amont.json) sans revue,
banc hors réseau. Les journaux du deb `f66bbeb2` ne sont pas réécrits. La `LICENSE` seule de l'archive ferait reculer l'expression de
`lies` (`BSD-3-Clause AND MIT`) : la notice MIT de `runtime/memmove_amd64.s`, liée au binaire neuf, entre dans la table. Les trois
entrées attendent la relecture du propriétaire ; d'ici là, `stdlib_amont` doit sortir KO (`NOASSERTION`).

## Additif (note de 2026-11-27T10:27:26Z) : étape 8, résultats du premier passage

[Résultats A1 à A4](../13a-licences/resultats/paquets-predictions.md), toutes tenues :
- banc : 17 cas, 0 écart ;
- `deb_amont` conforme (`Apache-2.0 AND MIT AND (MIT AND BSD-3-Clause)`) ;
- `modules_amont` par le chemin sans champ (M5 sans contrôle croisé, mesuré) ;
- `stdlib_amont` KO comme voulu (`NOASSERTION`), puisque aucune entrée de la table n'est revue.

Les mesures pour la revue sont au journal. Constat : le bloc « Texte de la licence Go » du `Comment:` du deb en service ne vient pas de la
`LICENSE` de l'archive, contrairement à ce qu'il dit : « Google Inc. » au lieu de « Google LLC », « All rights reserved », et la clause de
brevets de Debian au lieu de `PATENTS`. Rien n'est corrigé ; une correction demanderait une révision 1.0.0-4. Restent la revue des trois
entrées, le passage `-2`, puis l'étape 9.

## Additif (note de 2026-11-27T10:31:23Z) : notices du `Comment:` mesurées dans go1.26.11 (A5)

[Résultat](../13a-licences/resultats/paquets-predictions.md) ([journal](resultats/notices-go-amont.log)), A5 en partie tenue :
- **notice 3** : un seul fichier lié, `runtime/memmove_amd64.s`, qui ne nomme que Lucent, Vita Nuova Holdings et The Go Authors ;
  les quatre autres ayants droit cités par le `Comment:` ne sont que dans `cmd/` ou dans des fichiers non liés ;
- **notice 8** (Moshier) : aucun fichier lié ;
- **notice 9** (Sun) : `math/log.go` est lié, et sa notice SunPro n'est pas dans la table.

L'erreur sur la provenance (« texte repris du fichier LICENSE de l'archive ») vient du correctif écrit par la session sans mesure, et
validé le 26/11 ; l'écart « Google Inc. » / « Google LLC » était ouvert depuis le 16/11 (README de la 13a).

## Étape 8 terminée (note de 2026-11-27T10:52:17Z)

Revue de la table par le propriétaire : « Je valide les trois », verbatim (message à 10:51:13Z), sur la question « Comment valides-tu la
table traductions-go-amont.json ? ». Le passage `-2` de `stdlib_amont` est conforme : `BSD-3-Clause AND MIT`, 0 erreur
([A6](../13a-licences/resultats/paquets-predictions.md)). L'étape 8 est faite : `paquets.sh`, `stdlib`, M5. Réserves : liste fermée,
`math/log.go` sous `BSD-3-Clause`. Choix ouvert avant toute signature ou VSA de l'étape 9 : le `Comment:` du deb en service, contredit
par l'archive (corriger par une 1.0.0-4, qui change le digest, ou garder avec réserve). Suite : étape 9 (rejeu de la 10, VSA de
`734e2abd`).

## Décision (note de 2026-11-27T11:07:11Z) : révision 1.0.0-4

Décision du propriétaire « Corriger en 1.0.0-4 », verbatim, sur la question « Que faire du Comment: du deb 734e2abd, contredit par
l'archive ? ». [Carte de la cascade R0 à R10 et prédictions](resultats/revision-4-predictions.md). Le rejeu de la 10 portera sur le deb
1.0.0-4, et sa fenêtre de 24 h repart du build de ce deb.

## Additif (note de 2026-11-27T11:44:49Z) : 1.0.0-4, balayage des notices et expression de Go amont

- [R0, R0b](resultats/revision-4-predictions.md) : sur les 701 fichiers de go1.26.11 liés au binaire, trois notices de licence
  (Inferno, SunPro, fiat-crypto dans `edwards25519/scalar.go`) et une notice de domaine public (`aes/aes_generic.go`). Une erreur de
  ma part sur `bigmod/nat.go` a été corrigée par additif.
- Décision « Ajouter les deux » : l'expression de Go amont devient `BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro`, conforme
  ([A8](../13a-licences/resultats/paquets-predictions.md)).
- Suite : R1, le `Comment:` généré depuis l'archive, puis relu par le propriétaire.

## Additif (note de 2026-11-27T12:58:04Z) : 1.0.0-4, R1 fait à sec (dépôt seulement)

- [`copyright-go-amont.sh`](copyright-go-amont.sh) génère le `Comment:` de `packaging/debian/copyright` depuis l'archive go1.26.11 :
  textes pris par la table revue de la 13a et vérifiés par sha256, et décodage inverse du fichier produit. 30 cas, 0 écart, constats
  « Go » et « X11 » à 0 écart ([résultat](resultats/revision-4-predictions.md)).
- Changelog 1.0.0-4 daté `Fri, 27 Nov 2026 12:56:33 +0000`. [correctif-go-amont.patch](correctif-go-amont.patch) régénéré par
  [`correctif-go-amont.sh`](correctif-go-amont.sh) (269 lignes, contrôle P2 rejoué : 4 cas, 0 écart).
- Le diff mesure la cause de la 1.0.0-4 : l'ancien texte « Go » portait « Google Inc. » et un texte de brevets autre que `go/PATENTS`.
- **Rien dans Zot** : le texte entier attend la relecture du propriétaire.

## Additif (note de 2026-11-27T13:03:07Z) : R1 corrigé (passage `-2`)

L'introduction du `Comment:` disait que tous les blancs de début de ligne des notices étaient retirés. C'est faux pour l'en-tête de
`memmove_amd64.s`, qui garde son retrait (relevé par le conseiller). Elle donne maintenant une règle par forme, mesurée par deux cas, et
la notice 3 est mesurée pour tous ses noms. Passage `-2` : 36 cas, 0 écart, copyright `d8a1747f…`, correctif régénéré
([résultat](resultats/revision-4-predictions.md)). **Réserve** : `deb-go.sh` (`PKGGO`) et `paquets.sh` de la 13a (`CR3`, étape
`deb_amont`) restent sur la 1.0.0-3, jusqu'à R2. Texte à relire par le propriétaire ; rien dans Zot.

## Additif (note de 2026-11-27T14:23:04Z) : copyright de la 1.0.0-4 validé

Décision du propriétaire « Je valide », verbatim, sur la question « Valides-tu le copyright d8a1747f… de la 1.0.0-4 ? ». **R1 fait** ;
suite R2 ([carte](resultats/revision-4-predictions.md)).

## Additif (note de 2026-11-27T14:30:04Z) : 1.0.0-4, R2 préparé (partie hôte)

- La carte disait « build sur l'hôte » : c'est faux, le deb se construit dans le pod Kata d'essai, sur accord nommé. Correction par
  additif ([carte](resultats/revision-4-predictions.md)).
- Sur l'hôte : paquet source refait et lintian sur la source. Le premier passage a raté par ma faute (modes de `debian/` non
  appliqués). Le passage `-2` tient : le témoin redonne le `.dsc` du pod de la 1.0.0-3, le `.dsc` prédit pour la 1.0.0-4 est
  `37cb3aac`, et lintian rend le code 0, sans étiquette sur le copyright.
- [`deb-go-4.sh`](deb-go-4.sh), copie de `deb-go.sh` avec un dossier de travail neuf : `prealables` (packaging `d4b7f14c` deux fois)
  et `admission` tenus. `publier` est bloqué jusqu'à ce que le tag soit tranché (avant R3).

## Additif (note de 2026-11-27T14:57:59Z) : 1.0.0-4, R2 fait

- Essai en pod (accord « J'autorise ») : deb `b87f58bd…`, binaire `ce1a6502…` inchangé, copyright validé installé, analyse à 0 écart.
- Lintian : codes 0, sortie égale à celle de la 1.0.0-3. La prédiction du `.dsc` était fausse, par une faute de ma méthode (dates de
  `debian/`) ; la cause est mesurée et le `.dsc` reconstruit après coup.
- 13a sur ce deb : `stdlib_amont4` conforme (`BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro`) ; les comparaisons « Go » et « X11 »
  du deb avec l'archive sont à 0 écart.
- Suite : R3, packaging `d4b7f14c` dans Zot, sur accord nommé ([carte](resultats/revision-4-predictions.md)).

## Additif (note de 2026-11-27T15:04:47Z) : 1.0.0-4, R3 fait

Packaging publié dans Zot sur accord (« J'autorise ») : `entrees/sample-app/packaging-deb@d4b7f14c` sous le tag neuf `07d-4`, deux
poussées égales au layout local, copyright validé relu depuis Zot ; `07d` reste sur `b11c99a9`. Suite : R4 (lecture) et R5.

## Additif (note de 2026-11-27T16:14:40Z) : 1.0.0-4, R4 à R6 faits

- R4 : fermeture `e47f8719` et `construire-deb` `fc29f221` inchangées, mesuré.
- R5 : pipeline 1.0.0-4 signée et bundle `8ca3739a` poussé sous `07d-4` (accord).
- R6 : deb construit par la plateforme (`builds/sample-app-deb@17cc214b`, deux fois, égal à l'essai, provenance vérifiée). La porte ne
  relève aucune violation (VSA et scan refusés, attendus à R8 et à l'étape 9). Les déclencheurs basculent sur `8ca3739a`, et le
  rattrapage a reconstruit `17cc214b`. Chaque pas a eu son accord.
- Copies figées de la 1.0.0-3 : `deb-go.sh`, `construction-go.sh`, `porte-go.sh` et `declencheurs-go.sh` restent tels quels ; leurs
  variantes `*-4` portent la 1.0.0-4. Deux fautes de copie de ma part (un remplacement non appliqué, un haché réécrit) ont été
  relevées par les contrôles et consignées.
- Suite : R7 (OpenPGP), R8 (scan), R9 (VEX), R10 (relevés), puis l'étape 9.

## Additif (note de 2026-11-27T16:26:48Z) : 1.0.0-4, R7 préparé à sec

- Quatre copies (et le banc) écrites par remplacements explicites, originaux non modifiés : `openpgp-interne-4.sh` (une ligne, `DEB`),
  `openpgp-go-4.sh`, `lien-go-4.py`, `signes-go-4.sh`, `signes-go-4-banc.sh`. Journaux et fichiers archivés neufs (`*-4-*`) : rien
  de la 1.0.0-3 n'est réécrit.
- Prédictions R7a à R7i commitées ([carte](resultats/revision-4-predictions.md)). Signature (R7c), écritures dans `signes/**` (R7f)
  et attestations de lien (R7g) : sur accord nommé.

## Additif (note de 2026-11-27T16:32:40Z) : 1.0.0-4, R7 fait

- Sur l'accord « J'autorise les trois » : dépôt apt 1.0.0-4 signé par la clé OpenPGP du PoC ; `signes/sample-app-deb@17cc214b` et
  `signes/depot-apt@98797f91` publiés ; une attestation de lien par objet (clé lien), vérifiée en anonyme.
- Toutes les étapes à 0 KO. Un écart de décompte à `construire` (14 OK au lieu de 13) : le contrôle K5 tourne désormais, le secret lien
  existant ; cause mesurée ([carte](resultats/revision-4-predictions.md)).
- Suite : R8 (scan), R9 (VEX), R10 (relevés), puis l'étape 9.

## Additif (note de 2026-11-30T20:02:05Z) : 1.0.0-4, R8 préparé à sec

- Une copie, [`scan-go-4.sh`](scan-go-4.sh), écrite par remplacements explicites de `scan-go.sh` (non modifié) : cible portée de
  `734e2abd` (en service) à `17cc214b` ; dossier et journaux neufs (`scan-go-4-*`, `entrees-scan-4-*`) : rien de la 1.0.0-3 n'est réécrit.
- Prédictions R8a à R8e commitées ([carte](resultats/revision-4-predictions.md)). CronJob et Job du scanner (R8b), puis sc-stockage
  (R8c `fraicheur`, R8d `entrees-scan pose`) : sur accord nommé. Entre R8 et R9, le deb en service n'a pas de VEX (réserve écrite).

## Additif (note de 2026-11-30T20:11:41Z) : 1.0.0-4, R8 fait

- Sur l'accord « J'autorise les deux » : CronJob `scan/scan-sample-app-deb` porté sur `17cc214b`, un Job du scanner (5 vulnérabilités,
  0 KEV, 0 écartée, scan publié en referrer) ; `fraicheur-scan` (drop-in) et `entrees-scan` (pose) portés sur `17cc214b` ; vérification
  dans Grafana tenue. Toutes les étapes à 0 KO, 0 écart ([carte](resultats/revision-4-predictions.md)).
- Jusqu'à R9, le deb en service n'a pas de VEX : ses 5 entrées apparaissent ouvertes dans Grafana. Suite : R9, R10, puis l'étape 9.

## Additif (note de 2026-11-30T20:21:39Z) : 1.0.0-4, R9 jusqu'au brouillon

- Deux copies par remplacements explicites ([`vex-go-4-binaire.sh`](vex-go-4-binaire.sh), [`vex-go-4-brouillon-verif.sh`](vex-go-4-brouillon-verif.sh)),
  prédictions commitées. R9a (binaire de `17cc214b`) : 28 cas, 0 écart ; R9c (verdict du juge) : 7 cas, 0 écart.
- Brouillon du VEX chi de `17cc214b` (`07a-sbom-grype/vex/sample-app-deb-17cc214b.json`, `a155473b`), écrit depuis le texte validé de
  `734e2abd` : seuls changent le paquet, le digest et le journal cité. Fiches OSV et sources de chi : celles du 27/11, non refaites.
  **En attente de la validation du propriétaire** ; la signature demandera ensuite un accord nommé.

## Additif (note de 2026-11-30T20:42:42Z) : 1.0.0-4, R9 fait

- Brouillon du VEX chi de `17cc214b` validé par le propriétaire (« Je valide »), signé et publié sur accord nommé
  (`builds/vex/sample-app-deb@5639b111`, échéance 2026-12-30). Scan manuel : 5 vulnérabilités, 5 écartées par le VEX (`dc00b45b`).
  Grafana (auditeur) : séries et lignes du deb égales au scan, 1 document VEX. Toutes les étapes à 0 écart
  ([carte](resultats/revision-4-predictions.md)). Suite : R10, puis l'étape 9.

## Additif (note de 2026-11-30T21:05:13Z) : 1.0.0-4, R10 fait, cascade terminée

- Relevé des dates de la 20 réécrit (2 pins neufs de `17cc214b`), `releve-zot.sh` complété (21 cas, 0 écart), pose sur sc-stockage
  sur l'accord « J'autorise la pose » : dans Grafana, `kpi_pins_non_releves` du deb en service passe de 2 à 0
  ([e17](../20-kpi/resultats/e17-predictions.md)).
- La cascade R0-R10 est terminée, à 0 écart. Suite : l'étape 9 (rejeu de la 10, VSA), puis la clôture.

## Étape 9, relevé à sec et choix à faire (note de 2026-11-30T21:29:56Z), rien dans la VM

Modèle : ligne 11 de la révision 1.0.0-2 de la 06 (`s6b.sh`, 16/11). La copie ira dans la 07d : la 06 est close et `rejeu.sh`
lit `s6b.sh`. Relevé sur l'hôte, en lecture anonyme de Zot et dans le dépôt, sans ssh :
- **Racine avec Go amont refaite sur l'hôte** ([journal](resultats/e9-racine-sec.log), script `racine-go-sec.sh` commité avant
  le lancement) : chroot `aec1c7a9` tiré de la couche 2 de l'image de builder de la 06 (`749d746c`), archive go1.26.11 (`9849f4e0`,
  `.asc` vérifiée), commandes de `construire-builder` 07d sous `unshare -r` : chroot `6e91a3c7`, puis couche `afb00709`, **égale
  à la couche 2 de l'image `627a3614`** déclarée par la provenance. `tar` 1.35 sur l'hôte ; celui de la VM n'est pas relevé.
- **Provenances de `17cc214b`** : 6 enveloppes, dont 3 de PipelineRun, toutes sur les mêmes entrées (une par nom) : `9d63df4a`
  (fin 15:52:05Z), `6598accd` (15:58:34Z) et `c8945ca4` (rattrapage de R6, 16:13:44Z, le 27/11). 6 bundles horodatés.
  La porte de R6 (16:03:34Z) n'a jugé que 4 enveloppes, avant le rattrapage. Avec `c8945ca4`, le rebuild est possible à partir
  du 2026-11-28T16:13:44Z (et non 15:52:05Z) : la fenêtre est ouverte.
- **Go du domaine** : `outils-prefetch` `68e0ae70` porte go1.26.10. Le domaine a go1.26.11 dans `/usr/local/go` depuis le 25/11
  (R2 de la 10 pour `f5e6bcb0`, qui efface l'ancien arbre et l'archive). Le contrôle 6 de `verifier_deb.py` tomberait, et la
  politique du deb exige « la même version que celle d'`outils-prefetch` ». L'archive go1.26.10 est encore sur l'hôte (sha256
  `ccfe7ae8…`, égal à celui de R1 de la 10).
- **Politique** : la version du 16/11 ne dit pas d'où vient Go amont dans la racine ni comment le domaine le vérifie. Une
  version neuve, dans la 07d, est à faire approuver puis à figer par un commit poussé.
- **Poussée** : la garde de l'étape `vsa` refuse tant que HEAD n'est pas sur une branche distante. La VSA attend donc une
  poussée, qui emporte les commits de la liste revue à relire. `transporter`, `verifier`, `repetition` et `rebuild` peuvent
  passer avant.

Choix posés au propriétaire : l'`invocationId` retenu, la voie pour Go 1.26.10 dans le domaine, l'accord pour un relevé
de la VM en lecture (ssh, sans sudo).

## Décision (note de 2026-11-30T21:36:23Z) : étape 9, trois choix validés

« Je valide les trois » (message à 21:34:54Z) : invocation `c8945ca4` (rattrapage de R6, rebuild possible depuis le
2026-11-28T16:13:44Z) ; go1.26.10 installé à part dans la VM, `/usr/local/go` gardé en go1.26.11 ; relevé de la VM en lecture.
Pas 1 préparé : [`rejeu-go-releve.sh`](rejeu-go-releve.sh) et [prédictions](resultats/e9-predictions.md). `sc-replay` et son
réseau sont arrêtés : leur démarrage est à l'accord.

## Additif (note de 2026-11-30T21:47:40Z) : étape 9, pas 1 fait, copie et politique écrites à sec

- Pas 1 (accord « J'autorise ») : `sc-replay` démarrée, chroot `aec1c7a9` présent dans la VM, go1.26.11 seul, 12 Go libres ;
  écart : `gpgv` absent, `sqv` à sa place.
- Écrits à sec, rien lancé : [`rejeu-go-4.sh`](rejeu-go-4.sh) (copie de `s6b.sh` par [`rejeu-go-4-copie.py`](rejeu-go-4-copie.py),
  [diff](resultats/e9-copie.diff), étapes neuves `asc_domaine`, `go_domaine`, `racine`), copies des trois scripts du domaine dans
  [`rejeu/`](rejeu/), et la **politique neuve** [`rejeu/politique-replay-deb-go.md`](rejeu/politique-replay-deb-go.md), à approuver.
  [Prédictions](resultats/e9-predictions.md) P1b à P11, relues par le conseiller.

## Additif (note de 2026-11-30T22:15:55Z) : étape 9, rejeu fait jusqu'au rebuild

Sur « J'approuve et j'autorise » : signature de go1.26.10 téléchargée et vérifiée ; **racine avec Go amont refaite dans le
domaine, égale à la couche de l'image de builder `627a3614`** (sha256 de go.dev, signature acceptée par `sqv`) ; go1.26.10 sous
`/opt` ; 6 bundles vérifiés, provenance `c8945ca4`, 0 KO ; répétition puis **rebuild lien coupé `PASSED` : deb `b87f58bd…`,
manifeste `17cc214b…`**, la VM n'ayant rien émis. [Prédictions et résultats](resultats/e9-predictions.md). Reste : poussée
(après relecture de la liste revue), VSA, push de la VSA, porte, relevé de Zot.

## Additif (note de 2026-11-30T22:19:27Z) : étape 9 faite

Poussée de `1d56ff9e` (« Pousse 1d56ff9e »), puis sur « J'autorise les trois » : **VSA du deb `17cc214b` signée `PASSED`**
(politique `9d98a475`, provenance `c8945ca4`, go1.26.10), poussée dans `builds/vsa/sample-app-deb` (`5bca79d7`), relue avec
les clés croisées ; **porte rejouée : VSA et scan `ok`, 0 écart** ; `releve-zot.sh` 21 cas, 0 écart ; trace du push lue dans
Grafana. [Résultats](resultats/e9-predictions.md). Toutes les étapes de la carte sont faites : suite, la clôture de la 07d
(réserves et décisions à prendre).

## Clôture préparée à sec (note de 2026-11-30T22:48:33Z), rien clos

[Bilan et mesure](resultats/cloture-predictions.md). Élément « sans entrée `stdlib@1.24.4` » mesuré sur le deb en service `17cc214b`
([`cloture-stdlib.sh`](cloture-stdlib.sh), lecture de Loki par l'auditeur ; passage `-1` raté sur un filtre du script, passage 2 à
6 cas, 0 écart) : 5 entrées, toutes sur chi v5.2.3, 0 stdlib, 0 KEV. Seuil tenu élément par élément, avec une réserve : `17cc214b`
n'a été scanné que par des Jobs manuels créés depuis le CronJob ; le premier passage planifié est le 2026-12-01 à 11:15Z. Réserves
classées (levées, couplées, gardées). Les renvois « à la clôture » (bascule de `poc/packaging`, `746c2e11` et `3726ff0b` dans la
liste revue, `taches.yml` l. 110, rejeu de zéro, `g7-etat.sh`) forment un seul choix. Effort : 9 h 39 min 07 s avant cette tranche,
pour 16 h estimées (seuil 32 h). **La brique reste ouverte** : la clôture est un choix du propriétaire.

## Clôture (note de 2026-11-30T22:52:38Z)

**Brique 07d CLOSE, seuil atteint avec réserves.** Accord : choix du propriétaire « Clore avec réserves », verbatim (message à 2026-11-30T22:52:11Z), sur la question « Que faire de la 07d ? » (options « Clore avec réserves » et « Bascule d'abord »), recommandation du conseiller. La clôture
est réversible et n'est pas poussée à cette heure.

**Seuil** (réécrit le 26/11 à 15:55:55Z ; relu élément par élément dans le [bilan](resultats/cloture-predictions.md)) : le deb
1.0.0-4 `17cc214b` est compilé par Go amont go1.26.11 (archive vérifiée par sha256 et `.asc`) dans la racine de sbuild de l'image
de builder `627a3614`, construite par la pipeline de la plateforme. Il est signé par Chains et en OpenPGP (09), admis par la
porte, et scanné à **0 entrée stdlib** (5 entrées chi, 0 KEV, [mesure](resultats/cloture-stdlib.log)). Au-delà du seuil : VEX chi
`5639b111`, KPI relevés, VSA `PASSED` du domaine de rejeu (`5bca79d7`).

**Réserves** (liste complète et classement dans le [bilan](resultats/cloture-predictions.md) et sa correction datée) :
- ~~scan planifié~~ : **réserve levée** (note de 2026-12-01T11:20:58Z, [relevé](resultats/scan-planifie.log),
  [prédictions](resultats/scan-planifie-predictions.md)) : Job `scan-sample-app-deb-29935395` lancé par le calendrier du CronJob
  le 2026-12-01 de 11:15:00Z à 11:17:01Z, réussi, cible `17cc214b` ; 5 vulnérabilités, 0 KEV, 5 écartées par un VEX, referrer
  publié ; 11 cas, 0 écart. Texte d'avant : `17cc214b` n'a été scanné que par des Jobs manuels créés depuis le CronJob ;
  premier passage planifié le 2026-12-01 à 11:15Z, à lever par un relevé en lecture des Jobs ;
- **reporté au chantier du rejeu de zéro** (choix de ce jour) : bascule de `poc/packaging` (`debian/` et verrou encore en
  1.0.0-2), retrait de `construire-builder@746c2e11` et `construire-deb@3726ff0b` de la liste revue, commentaire de `taches.yml`
  (l. 110), `g7-etat.sh`, et le rejeu de zéro lui-même, qui reconstruirait encore `ed471138` et le deb `60f25f5c` exposé à
  `GO-2026-6859` ;
- `deb-go.sh` (`PKGGO`) et `etape_deb_amont` de la 13a figés sur la 1.0.0-3 : ne pas les relancer sans réécrire leurs constantes ;
- écart de la section 4 bis de la politique figée (`rejeu-go-4.sh` absent de `verifier.version`) ;
- VEX : `5639b111` échoit le 2026-12-30T20:26:48Z ; `575fe339` (`734e2abd`, 27/12) et celui de `60f25f5c` restent dans Zot ;
- `ed471138` daté avec réserve (e16) ; trace du compilateur à deux sauts et provenance de l'image de builder non lue par la porte
  (décision C) ; plan de sortie de Go amont non mesuré (doc 04) ;
- OpenPGP (attestation de lien non jugée, jetons non vérifiés, `signes/**` incomplet) ; traces absentes de Loki (ConfigMap
  `porte`, `kubectl replace`, gabarit, clé Transit `lien`) ; webhook non exercé ; premier `sbuild` de R6a en 2 197 s, cause non
  mesurée ; 13a (liste fermée, `math/log.go`) ; rpm compilé avec le Go de Rocky (hors 07d) ;
- domaine de rejeu : go1.26.10 sous `/opt/go1.26.10` ; `sc-replay` et le réseau `supply-chain-replay` encore démarrés à cette heure.

**Effort** : 9 h 46 min 22 s sur 145 tranches avant cette note ([carte](resultats/07d-carte.md)), plus la tranche de clôture
(ligne de la carte). Estimation 16 h, seuil de décision 32 h.

**Additif (note de 2026-11-30T22:58:19Z)** : sur l'accord « Arrête-les » (22:57:28Z), `sc-replay` arrêtée proprement et réseau
`supply-chain-replay` arrêté (A1-A4 conformes, [journal](resultats/e9-arreter.log), [prédictions](resultats/cloture-predictions.md)).
La réserve « `sc-replay` et son réseau encore démarrés » est levée ; go1.26.10 reste sous `/opt/go1.26.10` dans la VM.

**Additif (note de 2026-12-01T11:20:58Z)** : réserve « scan planifié » levée par un relevé en lecture seule (`scan-planifie.sh`, un seul
passage, 11 cas, 0 écart) du Job `scan-sample-app-deb-29935395`, premier passage planifié sur `17cc214b`
([prédictions et résultat](resultats/scan-planifie-predictions.md)). Heures hors du total de la clôture, notées dans la carte.

**Additif (note de 2026-12-01T11:58:04Z)** : trois renvois de la clôture sont traités par le chantier du rejeu de zéro « go-amont »
([protocole](../08-trust-plane/resultats/rejeu-go-amont-protocole.md), bloc D). Les notes ci-dessus ne sont pas réécrites.
- **Bascule de `poc/packaging` faite** (D1, `f9d22e8e`) : `debian/` et `verrou-deb.txt` y sont ceux de [`packaging`](packaging),
  à l'octet près. Effets hors rejeu, en réserve : `deb-go-4.sh prealables` (P2), `06/lintian.sh` (l. 253-256),
  `13a-licences/paquets.sh` (l. 103), `06/s1.sh essais` et `relance`. `rejeu.sh` tel quel s'arrêterait en échec au plus tard à
  « 06 (S4b) » (lu, non mesuré).
- **`g7-etat.sh` corrigé** (D3, v3, `5eeeaa29`) : l. 32 sur `17cc214b`, et aussi l. 30 sur `f5e6bcb0`, périmée depuis la 07c.
- **Retrait de `746c2e11` et `3726ff0b`** (D2) : tenu à sec (12 OK : 39 tests de la porte, tâches de `17cc214b` toutes
  listées), **non appliqué**, en attente de l'accord du propriétaire. `taches.yml` l. 110 suit D2.

**Additif (note de 2026-12-01T12:00:49Z)** : D2 appliquée sur l'accord du propriétaire « Oui, applique D2 » (12:00:08Z). `taches.yml` ne liste
plus `construire-builder@746c2e11` ni `construire-deb@3726ff0b`, et le commentaire de la l. 110 est complété. Les étapes
`prealables` de `pipeline-go.sh` et `construction-go-4.sh`, et `porte-go-9.sh poser`, échoueraient si on les relançait (réserve).

*Note de 2026-12-01T20:09:49Z* : après le rejeu de zéro « go-amont », le VEX `5639b111` est perdu avec Zot. Le même document validé est re-signé
sur « Re-signe les VEX » (clé `vex` neuve) : referrer `5ef2e7c2` de `17cc214b`, échéance 2026-12-31T20:09:11Z. `575fe339` et le
VEX de `60f25f5c` ne sont plus dans Zot (leurs digests non plus). Détail : `08-trust-plane/resultats/rejeu-go-amont-predictions.md`.

*Note de 2026-12-29T22:29:52Z* : VEX de `17cc214b` renouvelé le 29/12 (« Oui, les 5 énoncés », mêmes énoncés) : referrer `1ed2bcac`, échéance
2027-01-28T17:25:39Z ; `5ef2e7c2` reste dans Zot. Le scan qui suit compte 11 entrées, 0 KEV, 5 écartées, dont cinq entrées stdlib neuves,
sans VEX (corrigées en Go 1.26.12). Détail : branche
`claude/hermeto-go-replacement-eval-959d59`, `poc/benchmarks/remplacant-go/renouvellement-vex/cadrage.md`.
