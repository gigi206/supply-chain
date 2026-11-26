# Étape 6, première partie : packaging, entrées et pod d'essai du deb en Go amont, prédictions (2026-11-26T20:25:03Z)

Écrites avant tout lancement de [`deb-go.sh`](../deb-go.sh), et commitées avant lui. Le script lit les caches de la 06
(`s4d-06`) et du banc de la 07d sans y écrire. Rien n'est signé ni écrit dans Zot dans cette partie. Les valeurs du packaging
(`f0ed7a71`, `b11c99a9`) ont déjà été mesurées à la main (note du README de 20:17:39Z) : P1 et P2 les rejouent avec journal.

Accord nommé : le pod d'essai (`essai`). `prealables` et `analyse` n'utilisent que l'hôte.

## prealables (hôte seul)

- **P1.** Une copie de `poc/packaging` de HEAD, poussée en layout local par la commande de `s4c.sh`, donne `f0ed7a71` deux fois.
- **P2.** La variante `packaging/` est sans modification hors commit et égale au correctif appliqué à la copie (aucun `.orig` ni
  `.rej`). Son verrou a 158 lignes : celui de HEAD moins exactement `golang-1.24-go golang-1.24-src golang-go golang-src`, rien
  d'ajouté, égal à celui de la variante G du banc. Packaging corrigé : `sha256:b11c99a9…` dans deux layouts.
- **P3.** `construire-deb` de la 06 rendu avec `749d746c` est égal octet pour octet au rendu du cache de s4d ; rendu avec
  `627a3614`, il n'en diffère que par la ligne `image` (`< 749d746c > 627a3614`).
- **P4.** Entrées de s4d (reprise du 23/11) : `debian/` égal à `poc/packaging/debian`, verrou égal à HEAD, 162 paquets. Entrées
  d'essai : 4 chemins Go retirés du pool, `debian/` et verrou de la variante, modes de `preparer-deb` (fichiers en 0644, `rules`
  en 0755, dossiers en 0755) ; 158 paquets, chacun conforme au verrou ; fermeture égale à celle de la variante G du banc ; `src/`
  égal à celui du banc. Taille et sha256 de `entrees.tar` relevés, non prédits.
- **P5.** Script de l'essai sans variable Tekton, `sbuild --chroot=/opt/sbuild/trixie-amd64.tar` une fois, égal au script
  témoin du banc au libellé de la lecture seule près (le texte de `construire-deb` ne dépend pas de l'image).

## essai (cluster, accord nommé) et analyse (hôte)

- **A1.** Pod `essai-07d-deb` en `kata` sur `sc-build` ; racine de sbuild de l'image `6e91a3c7…` (étape 5).
- **A2.** Les 4 témoins réseau échouent ; fermeture revérifiée : 158 paquets.
- **A3.** Paquet source `sample-app 1.0.0-3`, `SOURCE_DATE_EPOCH 1795709179` (26/11/2026 16:06:19 UTC, changelog du correctif) ;
  sbuild en code 0, aucune ligne apt en http(s). Sommes de l'archive amont, du `.dsc` et de `debian.tar.xz` relevées.
- **A4.** `image.tar` : manifeste égal au journal, une couche qui contient le seul `sample-app_1.0.0-3_amd64.deb`, égal au
  journal, différent de `f66bbeb2` (en service) et de `c665ebea` (banc). Son sha256 n'est pas prédit.
- **A5.** `/usr/bin/sample-app` **égal à celui du deb go-1 du banc** (`ce1a6502…`) : mêmes sources, même Go, même racine,
  `-trimpath`, `-buildid=`, et `main.Version` vaut la version amont `1.0.0` dans les deux. Compilé par `go1.26.11`. Ni
  `Static-Built-Using` ni `Built-Using` ; version `1.0.0-3`.
- **A6.** Le deb contient 4 fichiers : le binaire, `changelog.Debian.gz`, `copyright` (égal à la variante) et
  `usr/share/lintian/overrides/sample-app` (égal à la dérogation de la variante). C'est la première mesure de l'installation de la
  dérogation par `dh_lintian` (non vérifiée jusqu'ici).
- **A7.** `.buildinfo` : aucune ligne qui nomme `golang` ou `/usr/local/go`, pas de `Build-Tainted-By`, 158
  `Installed-Build-Depends` égaux au verrou (extraction essayée sur le journal go-1 du banc : 158, 0 différence).
- **Suite.** Le manifeste de l'essai devient le digest attendu de l'artefact (`digest-attendu`), comme `s4d.sh prealables` en
  06. Ensuite, à part : lintian et scan hors ligne du deb de l'essai (sur le modèle de `lintian-go.sh` et `scan-hote.sh`), puis les
  écritures (packaging dans Zot, fermeture à 158, signatures), chacune sur accord nommé.

**Risques**
- A5 : si le binaire diffère, la cause est à lire (chemin de build, `web/dist`) avant toute signature ; l'essai ne s'arrête pas.
- Le pod copie environ 180 Mo d'entrées par morceaux, comme le banc (`entrees-G.tar` : 177 367 040 octets ; 4 pods tenus le 26/11).

## Additif du 2026-11-26T20:25:36Z : prealables

P1 à P5 tenues (`deb-go-prealables.log`, 0 KO). Entrées d'essai : 177 367 040 octets, sha256 `077b88a8…` (même taille que
`entrees-G.tar` du banc) ; script `b4dd3712…`. Suite : pod d'essai, sur accord nommé.

## Additif du 2026-11-26T20:29:04Z : admission, rapatriement, journal suffixé (avis du conseiller), avant tout lancement de l'essai

- **D1 (`admission`, ajoutée).** Le pod d'essai rendu passe l'admission en dry-run serveur (`pod/essai-07d-deb`), webhooks
  compris ; il est absent avant et après. L'image `627a3614` n'a jamais tourné comme conteneur.
- **Essai.** Attente du pod prêt portée à 600 s (premier tirage de `627a3614` sur `sc-build`). En succès comme en échec,
  `/w/sbuild.out`, `/w/sortie` et le paquet source (`.dsc`, archives) sont rapatriés dans le cache avant la suppression du pod.
  Le journal de la construction prend le suffixe du journal d'étape (`deb-go-essai-construire-2.log` pour un second passage).
- **Ce que l'essai ne prouve pas.** La fermeture est simulée (`bb7599a2` moins 4 fichiers) ; les entrées sont assemblées sur
  l'hôte, pas par `preparer-deb` ; la lecture seule des entrées n'est pas testée ; un seul passage.
- **Sous-étape suivante.** Le packaging corrigé ne sera pas poussé sous le tag `s4c` (celui de `f0ed7a71`) : tag `07d`, après
  lecture de qui lit ce tag.

## Additif du 2026-11-26T20:29:16Z : admission

D1 tenue (`deb-go-admission.log`) : pod rendu `649463ca…` accepté en dry-run serveur, absent avant et après.

## Additif du 2026-11-26T20:57:50Z : essai et analyse

Accord du propriétaire « J'autorise ». Essai (`deb-go-essai.log`, `deb-go-essai-construire.log`) : pod créé à 20:34:32Z, `kata`
sur `sc-build`, construction de 20:37:56Z à 20:56:53Z, code 0, pod supprimé ; `sbuild.out`, `/w/sortie` et le paquet source
rapatriés dans le cache. Analyse (`deb-go-analyse.log`) : **A1 à A7 tenues, 0 écart**.
- deb `sample-app_1.0.0-3_amd64.deb` : **`7d39e4281891213f60a6665d6214a10ea16e2f2de432389c2bad61bbb340f048`** (2 047 832 octets) ;
- binaire égal à celui du banc (`ce1a6502…`), `go1.26.11`, ni `Static-Built-Using` ni `Built-Using` ; dérogation lintian et
  `copyright` installés, égaux à la variante ; `.buildinfo` sans Go, 158 `Installed-Build-Depends` égaux au verrou ;
- paquet source : `.dsc` `793d29fd…`, archive amont `4028442b…` ;
- **digest attendu de l'artefact** (manifeste de l'essai) : `sha256:734e2abd6ea8db3c937776b58d139a56307b94396dac78ef1e89f87887bf6b97`
  (couche `69a4e247…`, configuration `44ffef97…`).

**Relevé non prédit** : sbuild a duré 1 035 s, contre 284 à 294 s pour les quatre builds du banc (même nœud, même taille de racine).
Phases lues dans le `.build` : mise en place du chroot et copie des 158 paquets de 20:40:22Z à 20:48:53Z, installation des
dépendances jusqu'à 20:52:09Z, build proprement dit 70 s (`Build-Time`). Aucun autre pod démarré sur `sc-build` après 20:30Z
(lecture du cluster). Cause non lue ; à surveiller au PipelineRun (délai de Tekton non approché).

## Additif du 2026-11-26T20:58:23Z : prédictions de lintian (étape `lintian`, hôte seul), avant son lancement

lintian 2.122.0 de la racine de la 06, `-I --show-overrides`, sur le `.dsc` et le deb rapatriés de l'essai (contrôlés par leur
sha256 avant). Base : `lintian-go.log` du banc (deb go-1 : `E: statically-linked-binary` et `W: no-manual-page` ; source G :
deux `I:`).
- **L1.** deb : code 0 ; exactement deux lignes, `O: sample-app: statically-linked-binary [usr/bin/sample-app]` (l'erreur du banc,
  maintenant dérogée) et `W: sample-app: no-manual-page [usr/bin/sample-app]` (comme le deb en service).
- **L2.** source : code 0 ; exactement `I: … debian-rules-parses-dpkg-parsechangelog [debian/rules:12]` et
  `I: … debian-watch-file-is-missing`, comme la source G du banc.
- **Risque.** Une étiquette sur la dérogation elle-même (par exemple un motif mal formé) donnerait une ligne de plus : écart compté.

## Additif du 2026-11-26T20:58:45Z : lintian, 1 écart de forme

`deb-go-lintian.log` (journal gardé, non relancé) : L2 tenue ; L1 : code 0, et les seules étiquettes sont
`O: sample-app: statically-linked-binary [usr/bin/sample-app]` et `W: sample-app: no-manual-page [usr/bin/sample-app]`, comme
prédit. **Écart compté** : la prédiction disait « exactement deux lignes », or `--show-overrides` imprime aussi le commentaire de
la dérogation, en 6 lignes `N:` (les 3 lignes `#` du fichier, remises en forme par lintian). C'est une erreur de ma prédiction sur
la sortie de lintian, pas du paquet : la justification de la dérogation est visible dans le rapport. Première mesure de la
dérogation sur un deb construit : l'erreur `statically-linked-binary` du banc (`E:`, code 2) devient `O:` (code 0).

## Additif du 2026-11-26T20:59:24Z : prédictions du scan (étape `scan`, hôte seul), avant son lancement

Base `vulndb/grype:2026-11-26` (construite le 2026-11-26T06:22:34Z, celle de l'étape 1), lue dans le vrai Zot en anonyme ;
Grype sous `unshare -rn` sur l'arbre extrait du deb de l'essai.
- **S1.** 0 entrée `stdlib`, `GO-2026-6859` absente.
- **S2.** Les mêmes 5 identifiants que le deb go-1 du banc (le binaire est le même) : `GHSA-3fxj-6jh8-hvhx GHSA-j6qf-3m9c-vwj3
  GHSA-mqqf-5wvp-8fh8 GO-2026-5775 GO-2026-5777`, tous sur `github.com/go-chi/chi/v5@v5.2.3`. Ce sont les entrées qu'un VEX du
  nouveau deb devra traiter (étape 7) ; le VEX en service est lié au digest `60f25f5c`.

## Additif du 2026-11-26T21:01:19Z : scan

S1 et S2 tenues, 0 écart (`deb-go-scan.log`) : Grype 0.104.1, base du 26/11 (couche `2e9c096b…`) ; 0 `stdlib`, `GO-2026-6859`
absente ; 5 entrées, toutes sur `github.com/go-chi/chi/v5@v5.2.3`, mêmes identifiants que le deb go-1 du banc.

## Additif du 2026-11-26T21:02:02Z : prédictions de la publication du packaging (étape `publier`, accord nommé), avant son lancement

Lu avant (Zot en anonyme, 20:59Z) : le dépôt `entrees/sample-app/packaging-deb` n'a que le tag `s4c` (`f0ed7a71`) ;
`b11c99a9` est absent. Aucun script ne lit un tag de ce dépôt : `s4b.sh`, `s4d.sh`, `s6b.sh`, `rejeu/verifier_deb.py` et
`rejeu/rebuild_deb.sh` le lisent par digest (`git grep`).
- **U0.** Variante sans modification hors commit ; `s4c` vaut `f0ed7a71` et `07d` est absent, avant.
- **U1.** Deux poussées sous `:07d` (compte `poc-ecriture`, identifiant dans un fichier 0600 effacé à la fin), même digest,
  `b11c99a9…`, égal aux layouts locaux de `prealables`.
- **U2.** Tirés par digest, les 7 fichiers sont égaux à la variante.
- **U3.** `s4c` vaut toujours `f0ed7a71` après : le packaging en service, la 06 et le rejeu ne changent pas.
Rien n'est supprimé dans Zot (pas de droit de suppression) : le tag `07d` et `b11c99a9` sont définitifs.

## Additif du 2026-11-26T21:03:13Z : publication du packaging

U0 à U3 tenues (`deb-go-publier.log`, accord « J'autorise ») : `entrees/sample-app/packaging-deb@sha256:b11c99a9…` sous `:07d`,
deux poussées, égal aux layouts locaux ; fichiers tirés par digest égaux à la variante ; `s4c` vaut toujours `f0ed7a71`.
