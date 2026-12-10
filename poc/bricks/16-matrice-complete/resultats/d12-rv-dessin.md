# Debian 12, RV : rejeu du deb bookworm dans `sc-replay` et VSA (dessin à sec, 10/12/2026)

Ce dessin suit la réponse « VSA à sec maintenant » du 10/12 à 15:55:37Z ([question](d12-suite-question.md)). Il ne lance rien : ni VM, ni ssh, ni réseau, ni Zot, ni cluster. Les valeurs viennent de fichiers du dépôt, avec chemin et ligne. Un inventaire délégué à un agent en lecture seule (10/12) a servi de carte ; les valeurs qui portent le dessin ont été relues directement, celles marquées « (relu) ».

Nom du jalon : **RV** (rejeu et VSA). « V » désignait déjà la viabilité dans le chantier d'auto-amorçage.

## Modèles

- **Étape 9 de la 07d** : [`rejeu-go-4.sh`](../../07d-deb-go126/rejeu-go-4.sh), 467 lignes, et [`rejeu/`](../../07d-deb-go126/rejeu/) (`rebuild_deb.sh`, `verifier_deb.py`, `vsa_deb.py`, `politique-replay-deb-go.md`). Ordre d'exécution (ligne 461) : `asc_domaine`, `go_domaine`, `racine`, `transporter`, `verifier`, `repetition`, `vsa_essai`, `rebuild`, `vsa`, `pousser_vsa`, `lire_vsa`.
- **Démarrage et arrêt** : `rejeu-go-releve.sh demarrer` et `arreter` de la 07d ([`e9-demarrer.log`](../../07d-deb-go126/resultats/e9-demarrer.log), [`e9-arreter.log`](../../07d-deb-go126/resultats/e9-arreter.log), relus) : réseau `supply-chain-replay` et domaine `sc-replay` démarrés puis arrêtés par virsh, autostart désactivé, ssh vérifié par la clé d'hôte attendue.
- **Chroot reconstruit dans le domaine** : étape `chroot` de [`s6b.sh`](../../06-deb-sbuild/s6b.sh) (lignes 50 à 55, relues), voie A de la décision 2 du 12/11 : mmdebstrap dans la VM, depuis l'instantané, lien ouvert, sous sudo, chroot comparé à celui de la plateforme. À la 06, le chroot est sorti **identique** (`s6b-chroot.log`, d'après l'inventaire).
- **Trace dans Grafana** : la poussée de la VSA de la 07d a été relue par l'auditeur dans Loki ([`e9-vsa-loki.log`](../../07d-deb-go126/resultats/e9-vsa-loki.log), relu : requêtes de `poc-replay` sur `builds/vsa/sample-app-deb`).

## Ce que la 07d a laissé et que RV réutilise (lu, non relu dans la VM)

Le dernier relevé du contenu de la VM date du 30/11 à 21:38:39Z (`e9-releve.log`, d'après l'inventaire). D'après ce relevé et les étapes qui ont suivi :

- `mmdebstrap` 1.5.7-1+deb13u1, `sbuild` et `libsbuild-perl` 0.89.3+deb13u4, `dpkg-dev` 1.22.22, `uidmap` ;
- cosign v3.1.4 ; `gpgv` absent, d'où sqv ;
- `/opt/go1.26.10`, le Go du domaine, installé à 21:52:51Z ;
- la clé de VSA sous `~/vsa/`.

Rien de tout cela n'a été relu depuis l'arrêt du 30/11 à 22:58:07Z. Le relevé de RV le relira avant toute écriture.

## Ce qui change pour bookworm

| Élément | 07d (trixie) | RV (bookworm) | Source |
|---|---|---|---|
| Deb jugé | `builds/sample-app-deb@17cc214b` | `builds/sample-app-deb12@ca044da7` | [`d12-d2-build.log`](d12-d2-build.log), lignes 100 et 139 |
| Invocation filtrée | `c8945ca4` | uid du PipelineRun `d-16-d12-deb-1`, `aab5cf5e…` | même journal, ligne 49 ; [`d12-d2.sh`](../d12-d2.sh), ligne 741 |
| Fichier deb | `sample-app_1.0.0-4_amd64.deb`, `b87f58bd` | `sample-app_1.0.0-4~deb12u1_amd64.deb`, `a572a077` (2 049 112 octets) | même journal, ligne 65 |
| Image de build citée | `sbuild-debian13@627a3614` | `sbuild-debian12@5b257f00` | même journal, ligne 152 |
| Fermeture deb | `builds/fermetures/sample-app-deb` | `builds/fermetures/sample-app-deb12@2ba7f426` | même journal, ligne 155 |
| Packaging | `d4b7f14c` | `5ab82372` (même dépôt, étiquette `16-d12`) | même journal, ligne 157 |
| Chroot sans Go | `aec1c7a9`, réutilisé de la 06 | `233a2b4f`, 439 498 240 octets, **à reconstruire dans la VM** | [`d12-b-build.log`](d12-b-build.log), ligne 132 (relu) |
| Chroot avec Go amont | `6e91a3c7` | `a63a4833`, 684 625 920 octets | même journal, ligne 133 (relu) |
| Couche du chroot | `afb00709` | `1690067a` | même journal, ligne 136 (relu) |
| Go amont du chroot | go1.26.11, `9849f4e0` | **la même archive** (`entrees/builders/go@2dfbca42`) | `builder-sbuild.signee.yaml`, lignes 405 à 408 (d'après l'inventaire) |
| Go du domaine | `/opt/go1.26.10` | inchangé (le vendor d'`outils-prefetch` est en go1.26.10, `d12-d2-build.log` ligne 90) | — |
| Chemin et suite de sbuild | `/opt/sbuild/trixie-amd64.tar`, `--dist=trixie` | `/opt/sbuild/bookworm-amd64.tar`, `--dist=bookworm` | `construire-deb.signee.yaml`, ligne 68 (d'après l'inventaire) |
| Entrées attendues | `sbuild-debian13`, `…/sample-app-deb` | `sbuild-debian12`, `…/sample-app-deb12` | [`verifier_deb.py`](../../07d-deb-go126/rejeu/verifier_deb.py), lignes 31 à 40 (relu) |
| Dépôt de la VSA | `builds/vsa/sample-app-deb` | `builds/vsa/sample-app-deb12`, celui que lit la porte | [`vsa.sh`](../../08-trust-plane/politique/porte/vsa.sh), lignes 22 à 25 |
| Politique | `politique-replay-deb-go.md`, figée au commit `9d98a475` | une copie bookworm, figée à son commit poussé | `rejeu-go-4.sh`, lignes 322 à 331 |

Point de vigilance : `verifier_deb.py` cherche les entrées par **fin d'URI** (ligne 123, relue). `…/sample-app-deb12` ne finit pas par `…/sample-app-deb`. Une copie avec les noms bookworm est donc nécessaire, pas un simple paramètre.

## Le chroot bookworm dans le domaine

Il suit le modèle de S6b, appliqué à la recette bookworm de la plateforme ([`construire-builder.signee.yaml`](../debian12/taches/construire-builder.signee.yaml), lignes 150 à 196, relues).

- **Commande** : `mmdebstrap --mode=root --variant=buildd --format=tar`, suite `bookworm`, `SOURCE_DATE_EPOCH=1789199741`. Les quatre crochets sont repris à l'identique :
  - hostname `sbuild` ;
  - `resolv.conf` vide ;
  - `sources.list` final à deux lignes, la chaîne exacte de la plateforme ;
  - `rmdir` du point de montage.
- **Sources** : deux sources http dans l'ordre de L1b, main d'abord.
  - main : `http://snapshot.debian.org/archive/debian/20261105T000000Z`, `InRelease` `77737fa4` ;
  - sécurité : `…/debian-security/20261207T000000Z`, `InRelease` `ae07932d`.
  - Les deux valeurs sont lues dans `builder-sbuild.signee.yaml`, lignes 645 à 652 (relu).
- **Écarts voulus**, ceux de S6b :
  - http au lieu de `file://`, donc ni le crochet `file-mirror-automount` ni le `rmdir` de son point de montage ;
  - `signed-by` explicite sur le trousseau de la VM.
- **Comparaisons**, sur le modèle C1 à C4 de S6b :
  - chaque `.deb` du cache figure dans [`chroot-bookworm.txt`](../debian12/chroot-bookworm.txt) (141 triplets, sha256 compris) ;
  - le chroot sans Go est égal à `233a2b4f` : taille, sha256, liste des noms ;
  - les paquets installés sont égaux aux 141 triplets ;
  - un témoin négatif.
- **Ajout de Go amont** : les trois commandes de la plateforme, sous `unshare -r`. Attendus : `a63a4833`, puis la couche `1690067a`.

**Risque principal**, lu et non mesuré : le chroot de la plateforme a été bâti par le mmdebstrap de la graine `627a3614`, celui de la VM est le 1.5.7-1+deb13u1 relevé le 30/11. À la 06, deux mmdebstrap de trixie ont donné le même chroot, mais la version de la graine n'est pas relue ici. Un écart sur `233a2b4f` arrêterait RV avant tout rebuild. La décision reviendrait alors au propriétaire.

**Trousseau** : celui de la VM (debian-archive-keyring de trixie) doit vérifier les deux `InRelease` de bookworm. C'est une prédiction : la graine, du même trousseau, porte trois signataires de bookworm et les clés de `bookworm-security` (mémoire du 07/12, non relue dans la VM).

## Étapes et accords

Chaque envoi aura ses prédictions commitées et son propre accord. Le script s'écrit après l'accord, puis il est commité, relu par le conseiller, recommité et seulement alors lancé.

| Envoi | Étapes | Où, et ce qui est touché | Accord |
|---|---|---|---|
| 1 | `demarrer`, `releve` | virsh sur l'hôte (`net-start`, `start`) ; ssh en lecture : système, place disque, paquets, Go, présence de la clé (`test -s`), trousseau ; depuis la VM, `InRelease` de main et de sécurité lus et vérifiés par sqv, sans rien installer | nommé : virsh, VM, réseau de la VM vers `snapshot.debian.org` |
| 2 | `chroot`, `racine` | sudo dans la VM, réseau de la VM vers `snapshot.debian.org` ; écritures sous `/home/replay/…` | nommé : sudo dans la VM, réseau |
| 3 | `transporter`, `verifier`, `repetition`, `vsa_essai` | hôte : lecture anonyme de Zot et clone de Forgejo ; VM : vérification de la provenance, répétition lien ouvert (sudo, `systemd-run`) | nommé |
| 4 | `rebuild` | virsh `domif-setlink` down puis up (lien coupé, 1 200 s au plus), sudo dans la VM | nommé : virsh |
| 5 | poussée git | l'étape `vsa` refuse tant que la politique et HEAD ne sont pas sur une branche distante (`rejeu-go-4.sh`, lignes 322 à 325) | « Pousse », avec la relecture de la liste de poussée |
| 6 | `vsa`, `pousser_vsa`, `lire_vsa`, `porte`, Grafana | signature de la VSA dans la VM par la clé du domaine ; poussée dans Zot par `poc-replay` ; lecture anonyme ; Job de la porte sur `ca044da7` ; trace dans Loki | nommé : signature, poussée de la VSA, Job dans le cluster |
| 7 | `arreter` | virsh `shutdown`, `net-destroy` | nommé |

Le délai de 24 h après `finishedOn` est largement dépassé : le PipelineRun a fini le 08/12 à 09:57:07Z (`d12-d2-predictions.md`, ligne 258, relu). La garde du script le contrôlera de toute façon.

## Fichiers à écrire après l'accord de l'envoi 1

Les fichiers de la 07d ne seront pas touchés. Les copies iront dans le dossier de la 16 :

- `rejeu-d12.sh`, copie de `rejeu-go-4.sh`, produite par un générateur avec une liste de remplacements explicites, comme `rejeu-go-4-copie.py` ;
- `rejeu-d12/`, copies de `rebuild_deb.sh`, `verifier_deb.py`, `vsa_deb.py` et de la politique.

Journaux : `resultats/d12-rv-<étape>.log`, jamais écrasés.

## Prédictions de l'envoi 1 (avant toute question)

| N° | Prédiction | Confiance |
|---|---|---|
| RV-1 | `sc-replay` et `supply-chain-replay` sont arrêtés au départ ; l'autostart est désactivé | moyenne (aucun relevé depuis le 30/11 ; le rejeu de zéro du 01/12 ne touche pas la VM, non vérifié) |
| RV-2 | ssh répond avec la clé d'hôte attendue en moins de 60 s | haute (12 s le 30/11) |
| RV-3 | Le relevé retrouve les paquets du 30/11, `/opt/go1.26.10`, `~/s6b/trixie-amd64.tar` (`aec1c7a9`), cosign v3.1.4 et la clé de VSA (`test -s`) | moyenne |
| RV-4 | Aucun fichier bookworm dans la VM | haute |
| RV-5 | Les `InRelease` de main et de sécurité, lus depuis la VM, ont pour sha256 `77737fa4` et `ae07932d` | haute (instantanés figés) |
| RV-6 | sqv les accepte avec le trousseau de la VM ; une copie altérée est refusée | moyenne (trousseau de la VM non relu) |
| RV-7 | La place libre du disque de la VM est relevée ; il faut au moins 2 Go pour deux tars de chroot et le cache de mmdebstrap | ordre de grandeur, extrapolé des tailles de B (0,44 + 0,68 Go), non mesuré |
| RV-8 | Les VM du cluster ne sont pas touchées (états avant et après égaux) | haute |

## Limites

- L'indépendance reste celle de la 10 : un domaine **technique**, administré par le propriétaire (écart D1 b documenté). Le chroot vient du même instantané, et Go amont de la même archive vérifiée.
- Que les journaux de la VM elle-même remontent dans Grafana n'est pas relu. La poussée de la VSA, elle, y est visible (précédent de la 07d).
- Temps de RV : non estimé.
- La réserve « scan planifié » reste hors de RV.

## Relectures

Le conseiller relit ce dessin après son commit, avant la question de l'envoi 1.
