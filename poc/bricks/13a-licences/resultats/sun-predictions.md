# Point C1 de la 13a : notice Sun du rpm, prédictions avant mesure

Écrit à 2026-12-02T08:44:18Z, avant tout lancement. Décision du propriétaire « Mesurer, puis reporter », verbatim, sur la question « Que fait-on de la notice Sun du rpm (point C1 de la 13a) ? » (choix proposés : mesurer, puis reporter ; reporter sans mesurer ; corriger le spec maintenant), après l'avis du conseiller. La correction est reportée au volet rpm quel que soit le résultat ; la mesure fixe la forme de la réserve.

État lu, non mesuré : la ligne 89 de [`sample-app.spec`](../../../packaging/sample-app.spec) (Release 2) dit « Based on code © 1993 by Sun Microsystems, Inc. All rights reserved. », reprise du copyright Debian de golang-1.24-src 1.24.4-1 ; 0 « is preserved » dans le spec ; le deb 1.0.0-4 de la 07d porte le bloc SunPro (`math/log.go`, [`paquets-stdlib_amont4.log`](paquets-stdlib_amont4.log), ligne 48), pas le rpm.

## Montage

- [`sun-fichiers.sh`](sun-fichiers.sh) (sha256 `c8642bb0b97b3cfb550b94729629a012a361d1f7b8a455069c0eba13fc3dcb86`) et [`sun-fichiers.py`](sun-fichiers.py) (sha256 `428625c56a074b7c4bff6146b1c97b73c37182d9eb8218f7c42f09a148276fbb`) ; hôte seul, sous `unshare -rn`, rien écrit hors du journal [`sun-fichiers.log`](sun-fichiers.log) ; ni cluster, ni VM, ni Zot.
- Entrées, sha256 épinglés : rpm livré `sample-app-1.0.0-2.el9.x86_64.rpm` `864d55f4…` (rpm de M4c et de M5b, [`m5b-rejeu-m5b-2-construction_rpm.log`](../../05-rpm-mock/resultats/m5b-rejeu-m5b-2-construction_rpm.log), ligne 56), copie locale ; `golang-src-1.25.9-1.el9_7.noarch.rpm` `5c219069…` de la fermeture du rpm ([`m4c-essai-preparer-pod.log`](../../05-rpm-mock/resultats/m4c-essai-preparer-pod.log), ligne 17), copie locale. Charges décompressées en mémoire par le zstd de l'hôte (v1.6.0).
- Critère : celui de `x11-fichiers` et de `lien_binaire` ([`traductions-go-amont.json`](../traductions-go-amont.json)) : chemin relatif à `src/` présent dans la table des lignes du binaire (`-trimpath`). Un fichier présent a au moins une fonction compilée dans le binaire ; un fichier absent n'en a aucune (ou n'a que des constantes et des types).
- Fichiers à en-tête Sun : ceux de `usr/lib/golang/src/` du golang-src qui contiennent « Sun Microsystems », classés bibliothèque, test, testdata, cmd.

## Prédictions

- **U1** : sha256 conformes ; NEVRA `sample-app-1.0.0-2.el9.x86_64` ; charge `cpio/zstd`.
- **U2** : version de Go inscrite dans le binaire : `go1.25.9` (déduite du verrou du rpm, `golang-bin 1.25.9`, jamais lue dans le binaire). Si elle diffère, ma phrase du 02/12 au propriétaire est fausse et sera corrigée.
- **U3** : au moins deux fichiers de bibliothèque à en-tête Sun, dont `math/log.go` et `math/log1p.go`.
- **U4** : `math/log.go` présent dans le binaire (comme dans le binaire de Go amont 1.26.11 du deb 1.0.0-4).
- **U5** : témoin positif `runtime/asm_amd64.s` présent ; témoin négatif `runtime/asm_arm.s` absent.
- Non prédit : `math/log1p.go` et les autres fichiers à en-tête Sun.

## Lecture prévue

- Au moins un fichier à en-tête Sun lié : la notice Sun exigée par cet en-tête n'est pas reproduite pour du code compilé dans un paquet livré ; réserve nommée de la 13a, correction à la prochaine Release du rpm (volet rpm), avec la liste mesurée.
- Aucun : la ligne 89 reste une attribution inexacte mais sans code de Sun compilé ; réserve plus légère, même report.
- Un témoin faux ou un sha256 différent : mesure non concluante, rien n'est consigné comme fait.

## Résultats (écrit à 2026-12-02T08:45:12Z)

Mesure lancée à 2026-12-02T08:44:28Z, code 0 ([`sun-fichiers.log`](sun-fichiers.log)) ; complément de 2026-12-02T08:44:53Z, code 0 ([`sun-entete.py`](sun-entete.py), [`sun-entete.log`](sun-entete.log)), écrit après la mesure pour archiver l'en-tête lu.

- **U1 tenue** : sha256 conformes ; `sample-app-1.0.0-2.el9.x86_64` ; charges `cpio/zstd` ; binaire `4da41556…` (5 978 032 octets).
- **U2 tenue** : `go1.25.9 (Red Hat 1.25.9-1.el9_7)`, `-trimpath=true`, `CGO_ENABLED=0`.
- **U3 tenue** : 15 fichiers de `src/` à en-tête Sun, tous dans `math/`, dont `math/log.go` et `math/log1p.go`.
- **U4 tenue** : `math/log.go` présent dans la table des lignes du binaire.
- **U5 tenue** : témoin positif présent, témoin négatif absent.
- Non prédit : les 14 autres fichiers à en-tête Sun sont absents, dont `math/log1p.go` (les occurrences `math/frexp.go` et `p224_sqrt.go` relevées par le motif ne sont pas les fichiers cherchés).
- En-tête de `math/log.go` dans golang-src 1.25.9 (sha256 `d8675d3d…`) : « Copyright (C) 1993 by Sun Microsystems, Inc. », « provided that this notice is preserved » (1 occurrence).

**Lecture** : du code sous en-tête Sun (`math/log.go`, SunPro) est compilé dans le rpm livré `864d55f4`, et le spec ne reproduit pas la notice que cet en-tête exige (ligne 89 : attribution seule, 0 « is preserved »). Réserve nommée de la 13a : **notice SunPro non reproduite pour du code compilé dans le rpm** ; correction reportée à la prochaine Release du rpm (volet rpm), avec la notice tirée du golang-src de la fermeture du rpm, pas du copyright Debian.

## Complément (écrit à 2026-12-02T08:47:48Z)

- Notice comptée dans le rpm lui-même, pas seulement dans le spec ([`sun-notice-rpm.py`](sun-notice-rpm.py), [`sun-notice-rpm.log`](sun-notice-rpm.log), 2026-12-02T08:47:36Z, code 0) : six fichiers hors binaire ; « Sun Microsystems » 1 fois (`golang-NOTICES`), « is preserved » 0 fois.
- Rpm en service : le rejeu de zéro du 01/12 a reconstruit le même rpm `864d55f4` ([`rejeu-go-amont-1-reprise-3.log`](../../08-trust-plane/resultats/rejeu-go-amont-1-reprise-3.log), ligne 1126) ; c'est aussi celui de M4c et de M5b.
- Formulation corrigée sur l'avis du conseiller : le fait mesuré est une notice non reproduite, pas une conclusion juridique. Précédent : pour le deb 1.0.0-4, le propriétaire a fait ajouter SunPro (« Ajouter les deux », 27/11/2026).
