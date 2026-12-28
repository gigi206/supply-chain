# Brique 16, Ubuntu 24.04 : S (signature OpenPGP, signes, scan, porte, Grafana), prédictions écrites à sec

Écrit le 28/12/2026, après la pose de Q ([`u24-q-predictions.md`](u24-q-predictions.md)), sur la consigne « Continue tant que tu peux », qui ne vaut que la préparation à sec. Modèle : S de Debian 12 ([`d12-s-predictions.md`](d12-s-predictions.md), [`d12-s.sh`](../d12-s.sh)). La VSA n'en fait pas partie : c'est RV.

## Faits lus ou mesurés à sec

| Fait | Source |
|---|---|
| Deb publié : `sample-app_1.0.0-4~ubuntu2404u1_amd64.deb`, sha256 `89aa7ad0…`, 2 048 852 octets ; couche `14ae4bfb…` ; manifeste `9a39e898…` sous `builds/sample-app-ubuntu2404` | [`u24-d2-build.log`](u24-d2-build.log), lignes 89, 97, 145, 146 |
| **Le layout de ce même manifeste est déjà sur l'hôte** (`16/u24-d/banc/image`, sha256 du manifeste revérifié) : la signature n'a pas besoin de Zot | mesuré le 28/12, 21:28:30Z et suite |
| Membres du deb : `debian-binary control.tar.xz data.tar.xz`. Le scanner n'ouvre que xz et gzip ; il refuserait le zstd, compression par défaut d'Ubuntu. `debian/rules` impose xz depuis P, pour cette raison | `ar t` sur l'hôte ; `scanner.sh`, lignes 72 à 75 ; `ubuntu2404/packaging/debian/rules`, ligne 15 |
| Binaire du deb : `ce1a6502…`, celui de Debian 13 et de Debian 12 | [`u24-d-banc.log`](u24-d-banc.log), UD-13 |
| Provenance de Chains de `9a39e898` : 2 enveloppes | `u24-d2-build.log`, UE-28 |
| **Cache de la graine `sbuild-debian13` disparu** (`08/telechargements/oci`) : la seconde vérification d'apt de Debian 12 n'est pas rejouable telle quelle | `ls` du 28/12 |
| Image amont `ubuntu:24.04` (`b7521181…`, amd64) présente sur l'hôte (`16/u24-i/oci`), une couche : apt 2.8.4ubuntu0.1, gpgv 2.4.4, **pas de sqv** | `var/lib/dpkg/status` de la couche |
| Base de Grype : renouvelée sur `sc-stockage` chaque jour à 08:00 UTC, rattrapée à l'allumage (`Persistent=true`). La porte refuse un scan fait sur une base de plus de 3 jours | `07b-carte.md` ; `policy-scan.yaml` |
| Clé « lien » : SPKI `813fa149…`, aucun rejeu de zéro depuis le 01/12 | journal `cle_lien` du rejeu ; S de Debian 12 l'a employée le 08/12 |
| Scans planifiés : image 09:30, deb trixie 11:15, deb bookworm 13:15 UTC (fin au plus tard 14:45) | `d12-s-predictions.md` |

## Ce qui change par rapport à Debian 12

1. **Deb pris dans le layout local**, au digest publié, au lieu d'être tiré de Zot. Le digest fait foi dans les deux cas.
2. **Seconde vérification d'apt dans l'image Ubuntu 24.04**, au lieu de la graine : c'est l'apt de la cible. Pour Debian 12, l'apt de bookworm n'avait pas été essayé (limite écrite). Le vérificateur y est gpgv, pas sqv : les motifs de refus changent.
3. **Noms** : `signes/sample-app-ubuntu2404`, `signes/depot-apt-ubuntu2404`, `builds/scan/sample-app-ubuntu2404`, CronJob `scan-sample-app-ubuntu2404`, sujet signé `sample-app-ubuntu2404`. Tous définitifs jusqu'au prochain rejeu de zéro.
4. **CronJob à 15:00 UTC**, après la fenêtre de bookworm. `scan_cible` est donc refusé de 09:00 à 16:59 UTC.
5. **Âge de la base de Grype relevé avant toute écriture**, car les VM sont souvent éteintes.
6. **OpenBao à desceller** après l'allumage (clés « lien » et « scanner »). La TSA et Chains ne sont pas recréées : S ne crée aucun TaskRun et n'horodate rien.

Fenêtre commune à toutes les étapes : **17:00 à 23:30 UTC** (la publication sous `signes/**` est refusée de 23:30 à 08:00).

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| US-1 | Layout local : manifeste `9a39e898`, une couche, le deb seul, sha256 `89aa7ad0…` ; membres en `.tar.xz` | acquise à sec |
| US-2 | Répétition à clé jetable, dans la racine Debian 13 : deux dépôts admis, sept témoins refusés, comme pour Debian 12 | haute |
| US-3 | Répétition dans l'image noble : mêmes verdicts. Motifs prédits : `NO_PUBKEY` (autre clé, sans `Signed-By`), `BADSIG` (Release modifié), `Hash Sum mismatch` (Packages et deb modifiés), `binary format` (signature binaire). Pour la signature SHA-1, refus prédit, texte inconnu | moyenne |
| US-4 | `signer` : dépôt signé par la clé du PoC (`C0658591BCF03A86`), deb inchangé, aucun en-tête de clé privée | haute |
| US-5 | Banc des signes, Zot et OpenBao simulés : 24 OK, 0 KO | haute |
| US-6 | Politique `lien-signature` égale au fichier ; secret neuf de 72 h au plus ; 33 OK, 0 KO | haute |
| US-7 | Aucun referrer sous les deux dépôts `signes/*-ubuntu2404` avant ; une attestation de lien sous chacun après ; provenance de Chains : 2 enveloppes | haute |
| US-8 | `verifier` admet les deux attestations par la clé « lien » et refuse la clé jetable | haute |
| US-9 | Rendu du CronJob égal à celui du deb trixie hors image, sujet, dépôt et horaire ; `scanner.sh` en service égal à l'arbre ; base de Grype de 3 jours au plus | haute |
| US-10 | Job de scan réussi ; referrers 0 → 1 ; bundle vérifié par la clé du scanner, sujet `9a39e898` | haute |
| US-11 | Relevé, non bloquant : 0 KEV, 0 énoncé VEX. Le nombre de vulnérabilités n'est pas prédit : 5 au 08/12 sur le même binaire, mais la base a changé | moyenne |
| US-12 | Specs des CronJobs `scan-sample-app-deb` et `scan-sample-app-deb12` inchangées | haute |
| US-13 | Job de la porte sur `9a39e898` : ec `true`, horodatage `ok`, scan `ok`, VSA `refus` : en échec par la seule VSA | haute |
| US-14 | Grafana : au moins une ligne par étape qui écrit, dans la fenêtre [début, fin + 60 s] | haute |
| US-15 | Trois VM éteintes sans rien forcer, aucun Job ni PipelineRun en cours, hors horodatage | haute |

## Préparation faite (28/12/2026)

- [`u24-s.sh`](../u24-s.sh), dérivé de `d12-s.sh` ; [`u24-s-vm.sh`](../u24-s-vm.sh), dérivé de `u24-q-vm.sh`, avec le descellement d'OpenBao.
- **Variantes** : tirées au passage 3 ([journal](u24-s-variantes.log)). Les passages [1](u24-s-variantes-passage1.log) et [2](u24-s-variantes-passage2.log) se sont arrêtés sur deux comptes de remplacements faux dans mon script.
- **US-1 tenue** ([journal](u24-s-openpgp_prealables.log), 21:32:10Z).
- **US-2 et US-3 tenues** au premier passage ([journal](u24-s-openpgp_repetition.log), 21:32:10Z à 21:32:14Z), avec une clé jetable, effacée. Dans la racine Debian 13 (apt 3.0.3, sqv) et dans l'image Ubuntu 24.04 (**apt 2.8.4, gpgv**), deux dépôts admis, sept témoins refusés, deb téléchargé égal à `89aa7ad0`. Le contrôle de la signature SHA-1 cherche « SHA1 » sans tenir compte de la casse : le nom du dossier du témoin suffit à le satisfaire. Texte lu à la main : `untrusted digest algorithm: SHA1` (noble), `SHA1 is not considered secure` (Debian). Les deux refus viennent bien de SHA-1.

## Boîte de l'accord

| Étape | Effets |
|---|---|
| `openpgp_signer`, `signes_banc` | hôte, sans réseau : **une signature par la clé OpenPGP du PoC** ; banc simulé. VM éteintes |
| `vm-demarrer`, `alloy`, `reprise` | trois VM allumées ; Alloy relancé (ssh, sudo sur `sc-stockage`) ; **OpenBao descellé** par `openbao.sh`, une signature témoin de la clé `chains` |
| `scan_sec` | lectures de Zot et du cluster, `--dry-run=server` |
| `lien_acces` | OpenBao, compte root lu par le script : **secret neuf** de 72 h au plus, une signature d'essai « lien », tentatives refusées sur les autres clés |
| `signes_construire`, `signes_publier` | **Zot, définitif**, par `poc-lien` : `signes/sample-app-ubuntu2404`, `signes/depot-apt-ubuntu2404` |
| `signes_attester`, `signes_verifier` | redirection locale vers OpenBao ; **deux signatures « lien »**, deux referrers définitifs ; vérification anonyme |
| `scan_cible` | **CronJob `scan-sample-app-ubuntu2404` créé** (chaque jour à 15:00 UTC, VM allumées), un Job lancé : une signature du scanner, **un referrer définitif** sous `builds/scan/sample-app-ubuntu2404` |
| `porte` | un Job de la porte, gardé (`juger` : suppression préalable du même nom, neuf) |
| `grafana` | comptes de lignes, compte auditeur |
| `vm-arreter` | trois VM éteintes |

Les signes et le scan sont indépendants : un échec des signes n'arrête pas le scan.

## Branches d'échec

- **Écart de US-2 à US-5** : rien n'a été écrit dans Zot ni OpenBao ; arrêt.
- **Politique `lien-signature` différente** : aucun secret créé, arrêt des signes ; le scan reste possible.
- **Échec de `publier` ou `attester` après une écriture** : rien n'est effacé, état consigné, pas de rejeu sans accord.
- **Écart de US-9, dont une base trop vieille** : aucun CronJob créé.
- **Échec de `scan_cible` après la création du CronJob** : il est gardé tel quel, décision du propriétaire.
- **Une KEV** : le Job de la porte refuse par `scan.kev_without_vex`. Un VEX serait un jalon à part.

## Limites écrites d'avance

- Pas de série de fraîcheur ni d'alerte pour ce scan (`fraicheur-scan` non touché, comme pour Debian 12). Sans scan pendant 7 jours, la porte refusera, et les VM éteintes ne scannent pas.
- S mesure un Job lancé à la main, pas un passage planifié.
- La porte refusera encore `9a39e898`, faute de VSA (RV).
- Un rejeu de zéro effacerait ces objets sans les refaire.
