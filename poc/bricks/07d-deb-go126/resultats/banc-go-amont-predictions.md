# Banc de faisabilité : sbuild hors réseau avec Go amont dans la racine de sbuild (voie a), carte et prédictions (2026-11-26T14:52:22Z)

Condition 1 de la direction Go amont. **À sec** : sur l'hôte, sans cluster, sans Zot en écriture, sans installation.

## Ce que l'hôte a déjà (lu le 26/11)

- La racine de S1 de la 06 (mmdebstrap, variante minbase, avec sbuild 0.89.3, mmdebstrap 1.5.7 et uidmap), extraite
  sous `~/.cache/supply-chain-poc/06/lintian/chroot` par l'étape lintian (468 Mo) ; `racine.tar` n'est plus en cache.
- Les entrées vérifiées de S4d (`~/.cache/supply-chain-poc/08/travail/s4d-06/entrees.tar`) : fermeture deb (pool et
  index), sources, `debian/`, verrou.
- L'archive `go1.26.11.linux-amd64.tar.gz` de la 07c (`~/.cache/supply-chain-poc/10/telechargements`, sha256 `9849f4e0…`).
- Manque : la racine buildd de sbuild (`trixie-amd64.tar`, image de builder dans Zot).

## Issues, écrites avant tout passage

- **tenu** : build hors réseau avec Go amont dans la racine de sbuild, deux builds identiques ;
- **infaisable, témoin tenu** : le témoin positif (même banc, racine et `debian/` inchangés, Go 1.24 de la fermeture)
  redonne le deb en service (`sample-app_1.0.0-2_amd64.deb`, sha256 `f66bbeb2…`, journal `s4d-pipeline.log` de la 06) et
  la voie (a) échoue : **seul ce cas déclenche le repli sur backports** ;
- **non concluant, témoin KO** : ni repli ni relance sans question au propriétaire.

## Mesures prévues (après P0)

Build hors réseau, `Build-Depends` sans golang ; sha256 de l'archive Go recontrôlé ; deux builds identiques ; ce que le
`.buildinfo` dit du compilateur ; tag lintian `missing-static-built-using-field-for-golang-package` ; témoin négatif (Go
retiré de la racine : le build échoue). La variante de `debian/` reste dans le dossier du banc.

## P0 : sonde unique de l'imbrication des espaces de noms (cette note)

sbuild en mode unshare crée son propre espace de noms utilisateur par `newuidmap`. Sur l'hôte, la racine tourne déjà dans un
espace de noms (`unshare --map-auto --map-root-user`, 65 536 sous-identifiants de l'utilisateur). Sonde : copie de la racine
dans `~/.cache/supply-chain-poc/07d/banc/racine`, `/etc/subuid` et `/etc/subgid` de la copie ramenés dans la plage projetée
(`constructeur:10000:50000`, la racine de S1 a `100000:65536`, hors plage) ; puis, en `constructeur`,
`unshare --map-auto --map-root-user --mount --pid --fork id -u` dans la copie, sans réseau.

| N° | Mesure | Prédiction |
|---|---|---|
| P0 | espace de noms imbriqué pour `constructeur` | non tranché : rend `0`, ou échoue sur `newuidmap` |

Critère : `0` → forme « hôte » pour le banc. Échec → pas d'autre essai ; la forme « pod » (modèle de S3, Kata, accord
nommé, plus « à sec ») est posée au propriétaire.

## Résultat de P0 (note de 2026-11-26T14:52:56Z)

Passage unique : [journal](banc-p0.log), 14:52:31Z à 14:52:34Z, dépôt `1de02683`. Copie de la racine faite (468 Mo, sous
`~/.cache/supply-chain-poc/07d/banc/racine`) ; `constructeur` (uid 1000) y tourne ; `unshare --map-auto --map-root-user`
échoue : « unshare failed: Operation not permitted », code 1.

**P0 non tenue : l'imbrication échoue sous cette forme.** Selon le critère, pas d'autre essai sur l'hôte sous cette forme.

Cause **déduite, non vérifiée** : la racine est entrée par `chroot` (fonction `dans` de `lintian.sh`), et le noyau refuse
la création d'un espace de noms utilisateur à un processus dont la racine n'est pas celle de son espace de montage. Un pod
(ou un conteneur rootless qui fait `pivot_root`, comme podman) n'a pas cette limite ; ce n'est pas mesuré ici.

Ce résultat ne dit rien de la voie (a) : c'est un échec de la forme du banc, pas un « infaisable » (le témoin n'a pas
tourné). Il n'ouvre donc pas le repli sur backports. Forme du banc posée au propriétaire.

Heures : 14:47:25Z à 14:52:56Z (lectures, `.asc` préparé, carte du banc, P0, note).

## Forme choisie : « Pod, modèle S3 » ; prédictions du banc en pod (note de 2026-11-26T14:57:13Z)

**Choix du propriétaire**, verbatim, sur « Quelle forme pour le banc de faisabilité ? » : « Pod, modèle S3 ». Ce choix fixe
la forme ; **le lancement des pods demande encore un accord nommé** (étape `builds`). Le banc n'est plus « à sec » au sens
du projet : il crée des pods dans le cluster (rien dans Zot, aucune signature).

Script : [banc-pod.sh](../banc-pod.sh). Modèle exact : étape `essai` de `s4d.sh` (pod Kata privilégié, label
`tekton.dev/task=construire-deb`, image de builder `749d746c` du gabarit rendu du rejeu du 23/11, script de `construire-deb`
tiré de ce gabarit). Entrées : `entrees.tar` gardé du rejeu du 23/11, qui a produit le deb en service. Quatre pods, l'un
après l'autre : `temoin` (tout inchangé), `go-1` et `go-2` (variante G : `debian/` sans golang ni `Static-Built-Using`,
`PATH` vers `/usr/local/go/bin`, verrou et pool sans les 4 paquets Go ; Go amont ajouté dans le pod à une copie de la racine
de sbuild, par `tar -r`), `negatif` (variante G, racine inchangée).

| N° | Étape | Mesure | Prédiction |
|---|---|---|---|
| B1 | prealables | verrou et `debian/` des entrées égaux au dépôt ; 162 paquets ; archive Go `9849f4e0…` ; image du gabarit `749d746c` | tenus |
| B2 | prealables | variante G : 158 lignes, 158 paquets, `Build-Depends` sans golang, `PATH` posé, `override_dh_gencontrol` absent | tenus |
| B3 | builds | témoin : build réussi, deb `f66bbeb2…` | tenu (même image, mêmes entrées, même script que le rejeu du 23/11) |
| B4 | builds | go-1 et go-2 : builds réussis | non tranché : c'est la question du banc |
| B5 | comparaison | go-1 et go-2 : même deb | tenu si B4 tient (le deb de la 06 est reproductible ; Go amont aussi, `-trimpath`, `-buildid=`) |
| B6 | comparaison | binaire de go-1 compilé par `go1.26.11` ; celui du témoin par `go1.24.4` | tenus |
| B7 | comparaison | négatif : échec, `go: not found` (ou `command not found`) dans le journal | tenu |
| B8 | comparaison | `.buildinfo` de go-1 : aucun paquet `golang-` ; aucune ligne ne nomme `/usr/local/go` | tenu : **le compilateur disparaît des métadonnées Debian** (constat attendu, pas un défaut du banc) |
| B9 | comparaison | `Static-Built-Using` : présent pour le témoin, absent pour go-1 | tenu |

Issues (rappel de la carte) : B3 et B4 tenues → **tenu** ; B3 tenue, B4 non tenue pour une cause liée à Go amont →
**infaisable, témoin tenu** (repli sur backports) ; B3 non tenue → **non concluant** (ni repli ni relance sans question).

## Résultat de l'étape prealables (note de 2026-11-26T14:59:11Z)

Premier passage ([journal](banc-prealables-1.log), 14:57:18Z) : KO sur « override_dh_gencontrol absent », **faute du
script** : le commentaire laissé dans `rules` de la variante G contient ce mot. Contrôle restreint aux lignes de règle
(`^override_dh_gencontrol`), étape relancée, hôte seul et hors ligne : [journal](banc-prealables.log), code 0.

- **B1 tenue** : verrou (`89d648b5`) et `debian/` des entrées égaux au dépôt ; 162 paquets ; archive Go `9849f4e0…` ; image
  `749d746c` dans le gabarit.
- **B2 tenue** : 158 lignes, 158 paquets, `Build-Depends` sans golang, `PATH` posé, plus de règle `override_dh_gencontrol`.
- Le tar T refait sur l'hôte est identique à `entrees.tar` (`5d5230a0`) ; tar G `f9d91987` ; scripts T `7e42c321`,
  G `e5c2541b`.
- Lu en plus : `debian/control` garde `Static-Built-Using: ${misc:Static-Built-Using}` ; sans la règle, la variable n'est
  pas définie. B9 dira si le champ disparaît.

L'étape `builds` attend l'accord nommé du propriétaire.
