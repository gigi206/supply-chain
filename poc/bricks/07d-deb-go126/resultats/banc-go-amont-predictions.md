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
