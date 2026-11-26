# Étape 1 de la 07d : index Debian à `20261126T000000Z`, prédictions (2026-11-26T13:49:44Z)

Écrites avant tout lancement. Le passage attend l'accord de téléchargement du propriétaire.

## Méthode

[index-instantane.sh](../index-instantane.sh), sur l'hôte seul, un passage. Téléchargements (aucun `.deb`) :
- `archive-key-12`, `archive-key-13`, `release-13` depuis `https://ftp-master.debian.org/keys/`, comme S1 de la 06 ;
- à `https://snapshot.debian.org/archive/debian/20261126T000000Z/` : `dists/trixie/InRelease`,
  `dists/trixie/main/binary-amd64/Packages.xz`, `dists/trixie-backports/InRelease`,
  `dists/trixie-backports/main/binary-amd64/Packages.xz`.
Tailles inconnues avant lecture. Intégrité : empreintes des clés comparées à `CLES` de s1.sh, signatures par `gpgv`,
puis sha256 des `Packages.xz` lu dans l'InRelease vérifié. Rangés sous `~/.cache/supply-chain-poc/07d/`.

## Prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| I1 | empreintes des trois clés | égales à `CLES` de s1.sh |
| I2 | InRelease de trixie | signé, tous les signataires parmi `CLES` (S1 en trouvait trois) |
| I3 | InRelease de trixie-backports | signé, tous les signataires parmi `CLES`. Hypothèse non tranchée : clés d'archive seules, sans la clé de release |
| I4 | les deux `Packages.xz` | sha256 égal à celui de leur InRelease |
| I5 | `golang-1.26-go` et `golang-1.26-src` | 1.26.11-1~bpo13+1 présents, sous `pool/main/g/golang-1.26/` (lu par la 07c le 24/11 ; une version plus récente peut les avoir remplacés) |
| I6 | `golang-go` / `golang-defaults` dans backports, `Depends` de `golang-1.26-go` | non tranché, relevé seulement |
| I7 | verrou en service (162 lignes) face aux index de trixie à cet instantané | non tranché : des paquets de trixie ont pu être mis à jour depuis le 05/11 |

## Critère

- I1 à I4 non tenues : rien n'est utilisé, l'étape s'arrête, aucune relance sans nouvel accord.
- I5 non tenue : la version disponible est relevée, la carte est revue avant toute suite.
- I7 : 162 lignes à l'identique → voie (ii), tâche `prefetch-deb` intacte. Sinon, la liste des lignes changées est
  archivée et le choix entre (i) et (iii) est posé au propriétaire.

## Additif avant passage (note de 2026-11-26T13:53:06Z), après relecture du conseiller

- **Garde ajoutée au script** : si I1 à I4 ne tiennent pas, aucun index n'est décompressé ni lu ; le journal dit « ARRÊT ».
  Avant, le script continuait malgré un écart, contre le critère ci-dessus.
- **I7 précisée** : les 4 lignes Go du verrou (`golang-1.24-go`, `golang-1.24-src`, `golang-go`, `golang-src`, lignes 43 à 46)
  seront remplacées de toute façon. La voie (ii) tient si les **158 autres lignes** sont à l'identique ; le script les
  compte à part (« dont hors Go »). Le critère « 162 lignes » écrit plus haut est remplacé par celui-ci.

## Résultat (note de 2026-11-26T13:57:21Z)

Passage unique sur l'accord « J'autorise » du propriétaire : [journal](index-instantane.log), 13:56:35Z à 13:56:45Z
(heures lues avant et après), dépôt `88d0faee`, **10 cas, 0 écart**, code 0. Téléchargé : 3 clés, 2 InRelease, 2
`Packages.xz` (9 679 304 et 311 792 octets), aucun `.deb`.

| N° | Mesuré |
|---|---|
| I1 | tenu : empreintes égales à `CLES` |
| I2 | tenu : 3 signataires, tous dans `CLES` ; InRelease `bfacad4c`, daté du 21/11/2026 09:15:44 UTC |
| I3 | tenu, hypothèse confirmée : 2 signataires, les clés d'archive 12 et 13, sans la clé de release ; InRelease `4667ce79`, daté du 25/11/2026 20:21:01 UTC |
| I4 | tenu pour les deux `Packages.xz` |
| I5 | tenu : `golang-1.26-go` (20 287 060 octets) et `golang-1.26-src` (23 511 008 octets) en 1.26.11-1~bpo13+1, sous `pool/main/g/golang-1.26/` |
| I6 | relevé : `golang-1.26-go` dépend de `golang-1.26-src` seul ; `golang-1.26-src` n'a pas de `Depends`. Dans backports, `golang-go` est en **2:1.27~1~bpo13+1** (Go 1.27) et `golang-src` en 2:1.26~1 et 2:1.27~1 ; pas de paquet binaire `golang-defaults` |
| I7 | **voie (ii) impossible** : 145 lignes sur 162 à l'identique, dont **141 sur 158 hors Go**. 17 lignes ont changé dans trixie depuis le 05/11 (mises à jour de sécurité ou de version mineure : glibc ×4, openssl ×2, nodejs ×2, xz-utils ×2, base-files, brotli, c-ares, nghttp2, patch, pcre2, zlib) |

Conséquences, selon le critère :
- `golang-go` de backports tirerait Go 1.27, pas 1.26 : il faut dépendre de `golang-1.26-go` nommément et appeler
  `/usr/lib/go-1.26/bin/go` (chemin à vérifier dans le paquet).
- Les deux paquets Go n'ajoutent aucune dépendance hors d'eux-mêmes : le verrou peut sans doute être complété de deux
  lignes sans build en réseau (déduit de l'index ; que sbuild s'en contente reste à mesurer).
- Le choix entre (i) deux instantanés et (iii) tout résoudre à nouveau est posé au propriétaire.

Heures : 13:53:06Z à 13:57:21Z (accord, passage, note).

Retouche après relecture du conseiller (note de 2026-11-26T14:00:20Z) : « voie (ii) impossible » ne vaut que **pour l'instantané
`20261126T000000Z`**. La cause des 17 lignes (« sécurité ou version mineure ») est **déduite** des numéros de version ; ce
qui est lu, c'est le champ `Version:` de l'InRelease de trixie : 13.7 (`0584fba3`, daté du 12/09/2026, gardé de S1 dans
`~/.cache/supply-chain-poc/08/travail/s1-06/hote/`) contre 13.8 (`bfacad4c`, daté du 21/11/2026 09:15:44 UTC). Une
version ponctuelle les sépare. Une sonde à un instantané antérieur au 21/11 est préparée : [prédictions](index-sonde-predictions.md).
