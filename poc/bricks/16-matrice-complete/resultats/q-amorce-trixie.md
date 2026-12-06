# Brique 16 : plan de sortie de l'amorce trixie, options avant la question

Écrit le 05/12/2026, à partir de 12:01:59Z, après le message du propriétaire « Ta recommandation » (2026-12-05T11:58:48Z, heure lue dans le journal de la session, tronquée à la seconde), lu comme « préparer à sec le plan de sortie de l'amorce trixie ». **Lecture locale seulement** : dépôt, journaux archivés et noms de dossiers du cache de l'hôte. Aucune requête externe, aucune lecture dans Zot, sur une VM ou dans le cluster. Le conseiller a relu le cadrage **avant l'écriture** ; il en a élargi le périmètre (quatre briques, pas deux), posé le critère de viabilité et la règle d'ici là.

## Pourquoi maintenant

- debuerreotype est « Risqué » le 09/12/2026 sans nouvelle release, sans pondération (doc 04, ligne 137 ; « Risqué au 09/12 (Reco.) », 2026-12-04T23:32:16Z ; [`verdict-j3.md`](verdict-j3.md)).
- Le doc 04 (ligne 243, point 6) : « Tout passage en « Risqué » déclenche la mise en œuvre du plan de sortie. »
- L'amorce trixie est une image produite par debuerreotype. Seuls le choix et la règle d'ici là sont à poser avant le 09/12 ; la mise en œuvre vient ensuite, jalon par jalon.

## L'amorce, lue dans les fichiers

- `debian:trixie-20261104-slim` : index `sha256:a72b4433…` (cité au doc 04, ligne 195), manifeste amd64 `sha256:7378260c…` (cité par les scripts et les tâches) ; lus dans [`sante-signatures.log`](../../05-rpm-mock/resultats/sante-signatures.log), lignes 22 et 25 ; même log, ligne 36 : manifeste amd64 identique à `trixie/slim/oci/index.json` de `docker-debian-artifacts`, ce qui **relie l'image au dépôt sans prouver son contenu** (doc 04, ligne 195).
- **Graine du rejeu** : `s1.sh amorce` de la 06 copie l'image par digest dans Zot (`amont/library/debian`) depuis le cache OCI de l'hôte ([README de la 08](../../08-trust-plane/README.md), ligne 2328 ; `miroir()` de `08-trust-plane/commun.sh`, ligne 55). Ce cache ne contient, sous `amont/library/`, que `debian` : **aucune image `sbuild-debian13` n'y est archivée** (noms de dossiers lus le 05/12).

## Périmètre : quatre briques, et la 16 par ricochet

| Brique | Rôle de l'amorce | Fichiers |
|---|---|---|
| 06 | Exécute apt et dpkg pour installer mmdebstrap hors ligne, puis bâtit la racine de `sbuild-debian13` | [`construire-builder.signee.yaml`](../../06-deb-sbuild/builder/construire-builder.signee.yaml), ligne 38 ; `s1.sh`, `s5.sh` |
| 06, 07d | Image de la tâche `prefetch-deb` (`apt-helper` télécharge l'instantané, sha256 contrôlés) | [`prefetch-deb.signee.yaml`](../../06-deb-sbuild/builder/prefetch-deb.signee.yaml), ligne 46 |
| 07d | Même rôle que la 06 pour le builder Go ; contrôle E11 de la provenance ; second vérificateur OpenPGP | [`construire-builder.signee.yaml`](../../07d-deb-go126/builder/construire-builder.signee.yaml), ligne 42 ; `builder-go.sh`, `pipeline-go.sh` (ligne 348), `openpgp-go*.sh`, `rejeu-bloc.sh` |
| 09 | Second vérificateur OpenPGP (apt 3.0.4, `sqv`, sans `gpgv`), distinct de la racine Debian (apt 3.0.3, `sqv` et `gpgv`) | `o2.sh`, `o4.sh` ; [`openpgp-go-4.sh`](../../07d-deb-go126/openpgp-go-4.sh), lignes 25 et 26 |
| 08 | Bloc 06 du rejeu de zéro, étape 1 (B1) | [README de la 08](../../08-trust-plane/README.md), ligne 2328 |
| 16 | `sbuild-debian13`, bâtie depuis l'amorce, est l'amorce de Debian 12 et le plan de sortie d'Ubuntu | [`verdict-j3.md`](verdict-j3.md) |

## Question 6 : plan de sortie de l'amorce trixie

### 1. Auto-amorçage par `sbuild-debian13` (Recommandé)

L'image du constructeur de la 06 (racine mmdebstrap de l'archive signée, avec apt, dpkg et mmdebstrap 1.5.7) remplace l'amorce dans ses rôles ; elle se reconstruit ensuite depuis elle-même.

- **Critère de viabilité** : l'image reconstruite par `construire-builder` **avec `sbuild-debian13` comme amorce** a le même digest que la génération courante. Le digest égal mesuré par la 07d ([README de la 07d](../../07d-deb-go126/README.md), ligne 415) l'est à amorce constante : il ne prouve pas ce critère.
- **Génération 0** : la génération courante a été bâtie par l'apt et le dpkg de l'amorce. Si le critère tient, l'image ne dépend plus de debuerreotype pour la suite ; sa première génération, elle, en est issue. Limite écrite, non levée.
- **Graine** : sans `sbuild-debian13` archivée hors de Zot, un rejeu de zéro devrait la rebâtir depuis l'amorce. Il faut donc archiver l'image (cache OCI de l'hôte, épinglée par digest) : jalon à part, sous accord.
- **`prefetch-deb`** : demande `apt-helper` dans l'image ; présent dans apt, non vérifié dans `sbuild-debian13`.
- **Second vérificateur OpenPGP** : `sbuild-debian13` a l'apt de l'instantané (3.0.3), comme la racine Debian du premier vérificateur. Le second **perdrait sa distinction** (deux apt différents). À décider au jalon OpenPGP ; non tranché ici.
- **Cascade** : changer l'image change les digests des tâches signées (`construire-builder` `ee7e49ac`, `prefetch-deb` `4dac0609`, préfixes lus dans [`rejeu-go-amont-etat.md`](../../08-trust-plane/resultats/rejeu-go-amont-etat.md) et `rejeu-go-amont-b5-banc.sh`), donc ceux des pipelines, des fermetures, du banc B5 et de `rejeu-bloc.sh`. Chaque pas demande une signature, un pod ou une écriture dans Zot, **sous accord à chaque fois**.
- **Budget** : cet effort n'est pas dans l'estimation de la 16 (4 pw). Proposé : un chantier à part, transverse (06, 07d, 08, 09), avec sa propre estimation écrite avec ses jalons, hors de la règle des 2× de la 16.
- **D'ici là** : aucun passage qui tire l'amorce après le 09/12 (voir la question 7).

### 2. Pondération limitée au digest figé `7378260c…`

Comme dnf 4 (doc 04, ligne 220) : debuerreotype reste « Risqué », mais cette seule image, déjà tirée et épinglée, reste admise dans ses rôles actuels.

- **Revient sur le « sans pondération » du 04/12** (« Risqué au 09/12 (Reco.) »).
- Atténuations : digest épinglé, aucune nouvelle image de debuerreotype tirée ; manifeste identique à l'OCI publié dans Git, ce qui relie l'image au dépôt **sans prouver son contenu** ; racine et paquets issus de l'archive signée, sha256 contrôlés.
- Aucun coût immédiat ; rien n'est interdit après le 09/12.

### 3. Attendre le relevé du 09/12

Un relevé de `debuerreotype/debuerreotype` sur `api.github.com` (accord nommé) le 09/12 ou après : une nouvelle release lèverait le « Risqué ».

- **Prix** : une attente de calendrier. Aucun commit depuis le 08/09/2026 (J3) : rien ne l'annonce.
- Sans release : retour à l'option 1 ou 2, avec l'interdit d'ici là.

## Question 7 : portée de l'interdit après le 09/12 (si l'option 1 ou 3)

Posée après la question 6, dont elle dépend (l'option 2 n'interdit rien).

| Option | Effet |
|---|---|
| **Les seuls passages qui tirent l'amorce** (Recommandé) | Interdits : reconstruction de `sbuild-debian13` depuis l'amorce, `prefetch-deb`, vérification OpenPGP dans l'amorce, bloc 06 du rejeu. Les images déjà bâties restent admises (contenu issu de l'archive signée). **Prix** : rejeu des blocs deb suspendu jusqu'à l'auto-amorçage ; cible Debian de la 16 non reconstructible d'ici là |
| Aussi les images bâties par elle | `sbuild-debian13` et ce qui en dérive (deb de sample-app, amorce Debian 12 et plan de sortie d'Ubuntu de la 16) interdits. **Incompatible avec l'option 1**, qui part de `sbuild-debian13` |

## Portée des réponses

La préparation à sec seulement : ni pod, ni écriture dans Zot, ni signature, ni modification des 06, 07d, 08 et 09, ni inscription au doc 04 avant la réponse. Chaque jalon de mise en œuvre sera écrit, prédit et commité avant sa question.

## Recommandation

**Option 1, puis « les seuls passages qui tirent l'amorce »**, relue par le conseiller **avant l'écriture** : la ligne 243 du doc 04 impose la mise en œuvre du plan de sortie ; l'option 2 revient sur une décision de la veille ; l'option 3 est une attente sans signe de release. L'option 1 est retenue à sec, **viabilité non mesurée**, avec le critère écrit plus haut.

## Réponses du propriétaire

- **Question 6** : « Auto-amorçage (Reco.) », verbatim, reçue à 2026-12-05T12:03:18Z (heure du résultat de la question dans le journal de la session, tronquée à la seconde). Retenu à sec, viabilité non mesurée. Ne vaut ni pod, ni écriture dans Zot, ni signature, ni modification des 06, 07d, 08 et 09. La question 7 s'applique.
- **Question 7** : « Passages seuls (Reco.) », verbatim, reçue à 2026-12-05T12:04:12Z (même méthode). Après le 09/12/2026 et jusqu'à la fin de l'auto-amorçage, les seuls passages qui tirent l'amorce sont interdits ; les images déjà bâties restent admises. Inscrit en place au doc 04, ligne 223, à 2026-12-05T12:04:34Z.

## Mise en œuvre

- **G1, graine du rejeu** : préparé à sec le 05/12 ([`g1-predictions.md`](../auto-amorcage/g1-predictions.md)), chrono à part ([`chrono.tsv`](../auto-amorcage/chrono.tsv)), hors du budget de la 16. **Fait** le 05/12 sur « Image et provenance (Reco.) » (19:47:44Z), passage de 19:53:19Z à 19:53:23Z, 0 écart : `627a3614` et ses objets `.att` et `.sig` gardés hors de Zot ; les trois autres digests cités ne sont plus servis (404).
- **Estimation du chantier** : écrite le 05/12 ([`estimation.md`](../auto-amorcage/estimation.md)), 22 h, seuil 44 h. Critère de viabilité rapporté à `627a3614` (tâche de la 07d), seule génération encore servie. Jalons suivants : V (viabilité), O (second vérificateur OpenPGP), C (cascade), R (reconstruction signée), Z (clôture) ; aucun ne tire l'amorce, sauf le témoin à amorce constante V0, au choix du propriétaire, daté (au plus tard le 09/12).
- **V, viabilité** : fait le 05/12 ([`v-predictions.md`](../auto-amorcage/v-predictions.md)), 0 écart : rejouée avec la graine pour image, la tâche `construire-builder` de la 07d produit `627a3614` ; **le critère « même digest que la génération courante » est tenu**. V0 non joué.
- **O, second vérificateur OpenPGP** : fait le 05/12 sur « Graine (Reco.) » (21:18:03Z ; [`o-question.md`](../auto-amorcage/o-question.md)). Le second passage, que la question 7 interdit dans l'amorce après le 09/12, se fera dans la couche racine de la graine ; il exécute les mêmes binaires d'apt et de sqv que la racine de signature de la 09 (mesuré à sec), d'où la perte de la diversité d'apt. Rôle relevé en plus du tableau ci-dessus : `o2.sh debian_amorce` a bâti la racine de signature de la 09 (génération 0), inscrit pour C.
- **C, cascade** : cadrée le 05/12 ([`c-cadrage.md`](../auto-amorcage/c-cadrage.md) ; réponses de 21:47:02Z et 22:01:11Z). Après le 09/12, ce que la question 7 suspend se lève par étapes. Une construction deb sur la fermeture et le builder en service ne tire pas l'amorce : `construire-deb` a pour image le builder. Une nouvelle fermeture deb redevient possible après C3 et C6, une reconstruction du builder après R. Le **rejeu de zéro** reste suspendu jusqu'à C5, qui vient après R : B1 copie l'amorce depuis docker.io, et B7, B8 et le second passage OpenPGP la tirent. C1 est fait le 05/12 ([`c1-predictions.md`](../auto-amorcage/c1-predictions.md), 0 écart) : la graine est servie sous `plateforme/graines/sbuild-debian13`. C2 est fait le 05/12 ([`c2-predictions.md`](../auto-amorcage/c2-predictions.md), 0 écart) : `prefetch-deb` et `construire-builder` ont la graine pour image, signées, bundles dans Zot ; la liste de la porte ne les connaît pas encore (C4). C3 est fait le 06/12 ([`c3-predictions.md`](../auto-amorcage/c3-predictions.md), 0 écart) : `builder-sbuild` et `prefetch-deb-sample-app` re-signées avec ces tâches, bundles dans Zot (étiquette `16`) ; première exécution en C6. C6 est fait le 06/12 ([`c6-predictions.md`](../auto-amorcage/c6-predictions.md)) : la nouvelle pipeline de fermeture, avec la graine pour image, redonne la fermeture en service `e47f8719`. R est fait le 06/12 ([`r-predictions.md`](../auto-amorcage/r-predictions.md)) : la nouvelle pipeline `builder-sbuild` redonne la graine `627a3614` : une reconstruction du builder par cette pipeline (`4e91e6d9`) ne tire plus l'amorce ; le rejeu de zéro gardait l'ancienne (`271dbb2f`) jusqu'à C5. C4 et C5 sont appliqués dans le dépôt le 06/12 ([`c45-predictions.md`](../auto-amorcage/c45-predictions.md), `c1342317`) : le rejeu restaure la graine (étape `graine`) et joue les nouvelles pipelines. La liste de la porte du dépôt ne cite plus les tâches à image d'amorce ; depuis le 06/12 (22:29Z), la liste est aussi posée dans la ConfigMap de la porte ([`pose-predictions.md`](../auto-amorcage/pose-predictions.md)). Depuis le 06/12 ([`openpgp-predictions.md`](../auto-amorcage/openpgp-predictions.md)), le second passage d'OpenPGP du rejeu vérifie dans la couche racine de la graine, mesuré par `repetition` avec une clé jetable ; `openpgp-go-4.sh`, `openpgp-go.sh` et `o4.sh` lancés seuls extraient encore l'amorce et restent interdits après le 09/12. **Chantier clos le 06/12** ([`z-cloture.md`](../auto-amorcage/z-cloture.md), « Clore, réserves (Reco.) ») : l'interdit de la question 7 ne vise plus rien en service ; les étapes closes qui tirent l'amorce restent interdites (doc 04, lignes 137 et 223).
