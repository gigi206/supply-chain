# Debian 12, RV : rejeu du deb bookworm dans `sc-replay` et VSA (dessin à sec, 10/12/2026)

Ce dessin suit la réponse « VSA à sec maintenant » du 10/12 à 15:55:37Z ([question](d12-suite-question.md)). Il ne lance rien : ni VM, ni ssh, ni réseau, ni Zot, ni cluster. Les valeurs viennent de fichiers du dépôt, avec chemin et ligne. Un inventaire délégué à un agent en lecture seule (10/12) a servi de carte ; les valeurs qui portent le dessin ont été relues directement, celles marquées « (relu) ».

Nom du jalon : **RV** (rejeu et VSA). « V » désignait déjà la viabilité dans le chantier d'auto-amorçage.

## Modèles

- **Étape 9 de la 07d** : [`rejeu-go-4.sh`](../../07d-deb-go126/rejeu-go-4.sh), 467 lignes, et [`rejeu/`](../../07d-deb-go126/rejeu/) (`rebuild_deb.sh`, `verifier_deb.py`, `vsa_deb.py`, `politique-replay-deb-go.md`). Ordre d'exécution (ligne 461) : `asc_domaine`, `go_domaine`, `racine`, `transporter`, `verifier`, `repetition`, `vsa_essai`, `rebuild`, `vsa`, `pousser_vsa`, `lire_vsa`.
- **Démarrage et arrêt** : `rejeu-go-releve.sh demarrer` et `arreter` de la 07d ([`e9-demarrer.log`](../../07d-deb-go126/resultats/e9-demarrer.log), [`e9-arreter.log`](../../07d-deb-go126/resultats/e9-arreter.log), relus) : réseau `supply-chain-replay` et domaine `sc-replay` démarrés puis arrêtés par virsh, autostart désactivé, ssh vérifié par la clé d'hôte attendue.
- **Chroot reconstruit dans le domaine** : étape `chroot` de [`s6b.sh`](../../06-deb-sbuild/s6b.sh) (lignes 50 à 55, relues), voie A de la décision 2 du 12/11 : mmdebstrap dans la VM, depuis l'instantané, lien ouvert, sous sudo, chroot comparé à celui de la plateforme. À la 06, le chroot est sorti **identique** (`s6b-chroot.log`, d'après l'inventaire).
- **Trace dans Grafana** : la poussée de la VSA de la 07d a été relue par l'auditeur dans Loki ([`e9-vsa-loki.log`](../../07d-deb-go126/resultats/e9-vsa-loki.log), relu : requêtes de `poc-replay` sur `builds/vsa/sample-app-deb`).

## Ce que la 07d a laissé et que RV réutilise (lu, non relu dans la VM)

Le dernier relevé du contenu de la VM date du 30/11 à 21:38:39Z ([`e9-releve.log`](../../07d-deb-go126/resultats/e9-releve.log), relu). D'après ce relevé et les étapes qui ont suivi :

- Debian 13, 4 vCPU, 5 931 Mi, compte `replay` (1000) ; 12 002 Mo libres sur `/` ;
- `mmdebstrap` 1.5.7-1+deb13u1, `sbuild` et `libsbuild-perl` 0.89.3+deb13u4, `dpkg-dev` 1.22.22, `uidmap` ;
- cosign v3.1.4 ; `gpgv` absent, d'où sqv ;
- unshare -r et unshare -rn fonctionnent ; une ligne de subuid et de subgid ;
- `/opt/go1.26.10`, le Go du domaine, installé ensuite à 21:52:51Z (`e9-go_domaine.log`, d'après l'inventaire), et `trixie-amd64-go.tar` créé par l'étape `racine` ;
- la clé de VSA sous `/home/replay/vsa/` (présence seulement).

Le rejeu de zéro ([`08-trust-plane/rejeu.sh`](../../08-trust-plane/rejeu.sh)) ne nomme pas `sc-replay` (grep, 10/12) : il ne l'a donc pas touchée. Les seuls scripts qui la nomment sont `rejeu-go-4.sh` et `rejeu-go-releve.sh` de la 07d.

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

C'est la voie A de la décision 2 du 12/11 (S6b), appliquée **par précédent, sans question** ; le propriétaire peut la refuser. Elle suit le modèle de S6b, appliqué à la recette bookworm de la plateforme ([`construire-builder.signee.yaml`](../debian12/taches/construire-builder.signee.yaml), lignes 150 à 196, relues).

- **Commande** : `mmdebstrap --mode=root --variant=buildd --format=tar`, suite `bookworm`, `SOURCE_DATE_EPOCH=1789199741`. Trois crochets de la plateforme sont repris à l'identique, comme à S6b :
  - hostname `sbuild` ;
  - `resolv.conf` vide ;
  - `sources.list` final à deux lignes, la chaîne exacte de la plateforme.
- S'y ajoute, comme à S6b, un crochet qui ne fait que lire le cache d'apt (relevé des `.deb`, pour C1).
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

**Risque principal**, lu et non mesuré : le chroot doit sortir égal à `233a2b4f`.
- La plateforme a affiché « mmdebstrap 1.5.7 » ([`d12-t-banc.log`](d12-t-banc.log), ligne 65), et B a la même ligne que le banc ([`d12-b-build.log`](d12-b-build.log), ligne 207).
- La VM avait 1.5.7-1+deb13u1 le 30/11. Même version amont ; la révision Debian de la graine n'est pas relue.
- La résolution des deux sources dépend aussi de l'apt de chaque côté : 3.0.3 dans la graine (mémoire du 05/12), non relevé dans la VM. Le relevé de l'envoi 1 le lira.
- Un écart sur `233a2b4f` arrêterait RV avant tout rebuild, et la décision reviendrait au propriétaire.

**Trousseau** : celui de la VM (debian-archive-keyring de trixie) doit vérifier les deux `InRelease` de bookworm. C'est une prédiction : la graine, du même trousseau, porte trois signataires de bookworm et les clés de `bookworm-security` (mémoire du 07/12, non relue dans la VM).

## Étapes et accords

Chaque envoi aura ses prédictions commitées et son propre accord. Le script s'écrit après l'accord, puis il est commité, relu par le conseiller, recommité et seulement alors lancé.

| Envoi | Étapes | Où, et ce qui est touché | Accord |
|---|---|---|---|
| 1 | `demarrer`, `releve` | voir « Envoi 1 en détail » | nommé : virsh, VM, réseau de la VM vers `snapshot.debian.org` |
| 2 | `chroot`, `racine` | sudo dans la VM, réseau de la VM vers `snapshot.debian.org` ; écritures sous `/home/replay/…` | nommé : sudo dans la VM, réseau |
| 3 | `transporter`, `verifier`, `repetition`, `vsa_essai` | hôte : lecture anonyme de Zot et clone de Forgejo ; VM : vérification de la provenance, répétition lien ouvert (sudo, `systemd-run`) | nommé |
| 4 | `rebuild` | virsh `domif-setlink` down puis up (lien coupé, 1 200 s au plus), sudo dans la VM | nommé : virsh |
| 5 | poussée git | l'étape `vsa` refuse tant que la politique et HEAD ne sont pas sur une branche distante (`rejeu-go-4.sh`, lignes 322 à 325). **RV ne peut pas finir sans ce « Pousse »**, qui embarque `c1342317`, `6640becc`, `construire-deb(.signee).yaml` (adresse du registre en clair) et les fichiers de S, à montrer avant | « Pousse », avec la relecture de la liste de poussée |
| 6 | `vsa`, `pousser_vsa`, `lire_vsa`, `porte`, Grafana | signature de la VSA dans la VM par la clé du domaine ; poussée dans Zot par `poc-replay` ; lecture anonyme ; Job de la porte sur `ca044da7` ; trace dans Loki | nommé : signature, poussée de la VSA, Job dans le cluster |
| 7 | `arreter` | virsh `shutdown`, `net-destroy` | nommé |

Le délai de 24 h après `finishedOn` est largement dépassé : le PipelineRun a fini le 08/12 à 09:57:07Z (`d12-d2-predictions.md`, ligne 258, relu). La garde du script le contrôlera de toute façon.

## Chemins de RV : rien de la 07d n'est écrasé

La copie de `rejeu-go-4.sh` recrée `~/s6b/r3` et `~/s6b/r5`, et fait `sudo rm -rf` de `~/s6b/r4` et de `/var/tmp/s6b-r4` (d'après l'inventaire : lignes 207 à 209, 220, 291 à 293). Ce sont les restes du rejeu trixie. RV ne les touche pas et écrit ailleurs :

| 07d | RV |
|---|---|
| VM : `/home/replay/s6b/{racine,r3,r4,r5}` | VM : `/home/replay/d12rv/{racine,r3,r4,r5}` |
| VM : `/var/tmp/s6b-r4`, `/var/tmp/s6b-mm` | VM : `/var/tmp/d12rv-r4`, `/var/tmp/d12rv-mm` |
| VM : `~/s6b/trixie-amd64.tar`, `trixie-amd64-go.tar` | VM : `~/d12rv/bookworm-amd64.tar`, `bookworm-amd64-go.tar` |
| hôte : `~/.cache/supply-chain-poc/07d/e9` et sa garde `vider` | hôte : `~/.cache/supply-chain-poc/16/rv`, garde `vider` à chemin littéral |

Tout effacement dans la VM se fera par chemin littéral sous ces dossiers, et sera nommé dans la boîte de son envoi.

## Fichiers à écrire après l'accord de l'envoi 1

Les fichiers de la 07d ne seront pas touchés. Les copies iront dans le dossier de la 16 :

- `rejeu-d12.sh`, copie de `rejeu-go-4.sh`, produite par un générateur avec une liste de remplacements explicites, comme `rejeu-go-4-copie.py` ;
- `rejeu-d12/`, copies de `rebuild_deb.sh`, `verifier_deb.py`, `vsa_deb.py` et de la politique.

Journaux : `resultats/d12-rv-<étape>.log`, jamais écrasés.

## Envoi 1 en détail

Commandes reprises de `rejeu-go-releve.sh` de la 07d (lignes 20 à 35, relues), pour `demarrer` :
- virsh, toutes avec `-c qemu:///system` : `net-info supply-chain-replay`, `domstate sc-replay`, `list --name` et `domid` de chaque VM `sc-*` (lecture de l'état des autres VM, avant et après), `net-list --name`, **`net-start supply-chain-replay`** s'il est inactif, **`start sc-replay`** si elle est arrêtée, `dominfo sc-replay` (autostart) ;
- ssh `replay@<IP de la VM>` avec la clé et le `known_hosts` du domaine (`~/.cache/supply-chain-poc/10/ssh`), `StrictHostKeyChecking=yes`, en boucle `true` jusqu'à 180 s.

Pour `releve` : un ssh en compte `replay`, **sans sudo**.
- Il lit : système, place disque, paquets (dont `apt`, `debian-archive-keyring`, `mmdebstrap`), Go, présence de la clé (`test -s`), contenu de `~/s6b`, absence de `~/d12rv` et de `/var/tmp/d12rv-*`.
- Depuis la VM, il lit les deux `InRelease` de bookworm (main et sécurité) en https, sans suivi automatique : une redirection suivie au plus, vers le même hôte seulement (geste de `lire()` de [`d12-releve.sh`](../d12-releve.sh), et non la forme V4b de S6b, dont `-L` suivrait n'importe quel hôte). La redirection de `snapshot.debian.org` reste sur le même hôte ([`d12-releve-reseau.log`](d12-releve-reseau.log), ligne 7, relu, pour main ; sécurité prédite pareille). Deux requêtes, plus leurs redirections.
- Il vérifie chacun par `sqv` avec le trousseau de la VM, puis refuse une copie altérée.
- Il n'écrit qu'un dossier temporaire `/home/replay/d12rv-releve`, effacé à la fin par chemin littéral. Rien n'est installé, rien n'est écrit ailleurs.

Corrigé après la relecture du script (après `041678d5`) : ni sonde `unshare`, ni sha256 des deux tars de `~/s6b`, ni `cosign version` (hors de la boîte de la question) ; `test -e` des chemins de RV gardé et consigné comme écart d'accord ; sqv jugé sur son code de sortie.

**Grafana** : aucune requête n'est dans la boîte de l'envoi 1. Les commandes virsh de l'hôte n'y sont pas visibles (précédent de l'agrandissement du 07/12).

La VM **reste démarrée** après l'envoi 1, pour l'envoi 2. Son arrêt est l'envoi 7, ou se fait plus tôt sur demande.

## Prédictions de l'envoi 1 (avant toute question)

| N° | Prédiction | Confiance |
|---|---|---|
| RV-1 | `sc-replay` et `supply-chain-replay` sont arrêtés au départ ; l'autostart est désactivé | haute (arrêt du 30/11 à 22:58:07Z ; le rejeu de zéro ne nomme pas la VM) |
| RV-2 | ssh répond avec la clé d'hôte attendue en moins de 60 s | haute (12 s le 30/11) |
| RV-3 | Le relevé retrouve les paquets du 30/11, `/opt/go1.26.10`, `~/s6b/trixie-amd64.tar` (`aec1c7a9`) et `trixie-amd64-go.tar` (tailles seulement), et la clé de VSA (`test -s`) ; cosign non relevé (hors de la boîte) | haute, sauf mises à jour automatiques de paquets : un écart de version est relevé, pas corrigé |
| RV-4 | Aucun fichier bookworm dans la VM | haute |
| RV-5 | Les `InRelease` de main et de sécurité, lus depuis la VM, ont pour sha256 `77737fa4` et `ae07932d` | haute (instantanés figés) |
| RV-6 | sqv les accepte avec le trousseau de la VM ; une copie altérée est refusée | moyenne (trousseau de la VM non relu) |
| RV-7 | Plus de 10 Go libres sur `/` de la VM (12 002 Mo le 30/11, moins Go 1.26.10 et `trixie-amd64-go.tar`) ; RV demande de l'ordre de 2 Go (deux tars de chroot, cache de mmdebstrap) | moyenne ; le besoin de RV est extrapolé des tailles de B (0,44 + 0,68 Go), non mesuré |
| RV-7b | `apt` de la VM relevé ; sa version, comparée à 3.0.3 (graine), est notée sans critère | relevé |
| RV-8 | Les VM du cluster ne sont pas touchées (états avant et après égaux) | haute |

## Envoi 1, fait le 10/12/2026

Accord : « Lancer l'envoi 1 (Reco.) » (question 16:07:10Z, réponse 16:07:18Z). Script [`d12-rv-domaine.sh`](../d12-rv-domaine.sh), avec [`d12-rv-releve-vm.sh`](../d12-rv-releve-vm.sh). Relu par le conseiller après `041678d5`, corrigé en `639cbf46` ; les corrections n'ont pas été relues.

| Étape | Journal | Heures | Résultat |
|---|---|---|---|
| `demarrer` | [`d12-rv-demarrer.log`](d12-rv-demarrer.log) | 16:14:09Z à 16:14:17Z, code 0 | **RV-1 tenue** : réseau et VM arrêtés au départ, autostart désactivé. **RV-2 tenue** : ssh répond 7 s après le démarrage. **RV-8 tenue** : identifiants des VM du cluster inchangés (6, 7, 8) |
| `releve` | [`d12-rv-releve.log`](d12-rv-releve.log) | 16:14:25Z à 16:14:26Z, code 0 | voir ci-dessous |

Prédictions du relevé :

- **RV-3 tenue**. Écarts de version relevés et non corrigés :
  - `uidmap` est passé de 1:4.17.4-2 à 1:4.17.4-2+deb13u1 depuis le 30/11 (mise à jour non tracée par RV) ;
  - `trixie-amd64-go.tar` fait 696 913 920 octets.
  - Les autres paquets du 30/11 sont aux mêmes versions, dont `mmdebstrap` 1.5.7-1+deb13u1. `/opt/go1.26.10` est présent, ainsi que la clé de VSA (présence seulement).
- **RV-4 tenue** : aucun chemin de RV dans la VM.
- **RV-5 tenue** : sha256 des deux `InRelease` égaux à la pipeline signée (`77737fa4`, `ae07932d`). Chaque requête a été redirigée une fois vers le même hôte ; 4 requêtes en tout, toutes vers `snapshot.debian.org`.
- **RV-6 tenue** : sqv `-n 1` accepte les deux `InRelease` avec le trousseau de la VM (`debian-archive-keyring` 2025.1).
  - main porte 3 signataires, et `-n 3` passe ;
  - sécurité en porte 2, et `-n 3` échoue (relevé, sans critère) ;
  - les deux copies altérées (un octet de `Date:`) sont refusées.
- **RV-7 tenue** : 11 204 Mo libres sur `/`.
- **RV-7b relevée** : **apt 3.0.4 dans la VM**, contre 3.0.3 dans la graine qui a bâti le chroot de la plateforme (mémoire du 05/12). C'est un second écart d'outil, avec la révision Debian de mmdebstrap. Il pèse sur la prédiction « chroot égal à `233a2b4f` » de l'envoi 2.
- **RV-8 tenue**.

Écart d'accord, déjà écrit dans le script : `test -e` des chemins de RV (V3). Pour la sortie réseau de la VM, le relevé ne compte que les requêtes de `curl`.

**Laissé** : `sc-replay` et `supply-chain-replay` restent démarrés, pour l'envoi 2. `/home/replay/d12rv-releve` a été effacé.

## Envoi 2 : chroot bookworm et racine avec Go, prédictions écrites à sec le 10/12/2026

Préparé sur « continue » (10/12), après l'envoi 1. Sans ssh, sans virsh, sans cluster. Modèles relus :
- étape `etape_chroot` de [`s6b.sh`](../../06-deb-sbuild/s6b.sh), lignes 407 à 497 ;
- étape `etape_racine` de [`rejeu-go-4.sh`](../../07d-deb-go126/rejeu-go-4.sh), lignes 104 à 157 ;
- commande de couche de la plateforme ([`construire-builder.signee.yaml`](../debian12/taches/construire-builder.signee.yaml), lignes 196 à 198).

Les trois entrées Go sont présentes sur l'hôte (`test -s`, 10/12) : l'archive go1.26.11 (`~/.cache/supply-chain-poc/10/telechargements`), sa signature `.asc` et la clé de Google en armure (`~/.cache/supply-chain-poc/07d/asc`, `asc-cle`).

### Ce que fera l'envoi 2 (boîte de la question)

**`chroot`** : sudo dans la VM, réseau de la VM vers `snapshot.debian.org`.
- Un `ssh replay@sc-replay sudo bash -s` exécute `mmdebstrap --mode=root --variant=buildd --format=tar bookworm`, avec :
  - les deux sources http de l'instantané (main 20261105T000000Z, sécurité 20261207T000000Z), `check-valid-until=no`, `signed-by` sur le trousseau de la VM ;
  - `SOURCE_DATE_EPOCH=1789199741`, `TMPDIR=/var/tmp/d12rv-mm` ;
  - les trois crochets de la plateforme et le crochet de lecture du cache.
- Sortie : `/home/replay/d12rv/bookworm-amd64.tar`.
- Puis C1 à C4, sur le modèle de S6b :
  - C1 : chaque `.deb` du cache figure dans [`chroot-bookworm.txt`](../debian12/chroot-bookworm.txt), par sha256 ;
  - C2 : sha256 et taille du chroot, comparés à `233a2b4f` et 439 498 240 octets ;
  - C3 : contrôle T-12 de [`d12-t.sh`](../d12-t.sh) (lignes 489 à 495) : triplets `nom version arch` des paquets installés, lus dans `var/lib/dpkg/status` ; différence symétrique avec les trois premières colonnes de la liste, qui portent l'époque (`bsdutils 1:2.38.1-5+deb12u3`, ligne 9) ;
  - C4 : témoin négatif. Un `mmdebstrap --variant=essential` de main seule, avec le trousseau des clés retirées de la VM, doit être refusé sur la signature.
- La liste des noms et le détail `tar -tv` du chroot sont gardés dans la VM, pour un diagnostic si C2 diffère. Les listes de référence de la plateforme ne sont **pas** tirées de Zot dans cet envoi : ce serait une lecture du vrai Zot (couche `1690067a`), à demander à part.
- Écritures : `/home/replay/d12rv/` (chroot, journaux de mmdebstrap, listes), avec `chown replay`. `/var/tmp/d12rv-mm` et `/home/replay/d12rv/temoin.tar` sont effacés par chemin littéral, et aussi par `trap`.

**`racine`** : VM, compte `replay`, **sans sudo**, `unshare -r`.
- Sur l'hôte : l'archive go1.26.11, son `.asc` et `google.asc` sont copiés dans `~/.cache/supply-chain-poc/16/rv/racine`, mis en un tar, puis le dossier est effacé (garde à chemin littéral).
- Copie vers la VM par `scp`, dans `/home/replay/d12rv/racine`.
- Dans la VM :
  - sha256 de l'archive (`9849f4e0`) ;
  - signature `.asc` vérifiée par sqv, avec contrôle de l'empreinte de la clé de Google ;
  - chroot recopié en `bookworm-amd64-go.tar` ;
  - Go ajouté par les trois commandes de la plateforme, sous `unshare -r`, `umask 022` ;
  - sha256 du tar avec Go ;
  - couche recalculée par la commande de la plateforme, avec `opt` et `opt/sbuild` en 0755 comme à la 07d.
- `/home/replay/d12rv/racine` est effacé à la fin.

**Réseau de `chroot`** : contrairement à l'envoi 1, apt suit seul les redirections, et le nombre de requêtes n'est pas borné (index et paquets de deux sources, puis l'`InRelease` du témoin). L'hôte n'est contrôlé qu'après coup, sur ce que journalise mmdebstrap. Or le journal de S6b ne porte qu'une ligne `Get:` ([`s6b-chroot.log`](../../06-deb-sbuild/resultats/s6b-chroot.log), ligne 108) : le compte des requêtes et de leurs hôtes est donc **non mesuré**. Aucune option n'est ajoutée à mmdebstrap pour le mesurer, car elle s'écarterait de la recette de la plateforme.

**Ordre** : `racine` ne part que si `chroot` rend 0. Elle sort avant toute copie si le chroot sans Go diffère de `233a2b4f`.

Pas de requête réseau dans `racine`. Rien n'est touché dans `~/s6b`, ni dans le cluster, ni dans Zot, ni dans Grafana. Aucune signature.

### Relecture

Le conseiller a relu ces prédictions après `2e95308d`. Retouches faites ensuite, **non relues** :
- RV-10 ramenée au précédent de S6b (63 `.deb` pour 122 paquets) ;
- RV-11 relevée à moyenne-haute, par le précédent de V et l'absence d'avertissement de montage ;
- RV-14 marquée « non mesurée », avec la limite du réseau écrite ;
- C3 repris de T-12 ;
- ordre `chroot` puis `racine` écrit.

### Scripts (écrits après l'accord)

« Lancer l'envoi 2 (Reco.) » : question à 16:23:03Z, réponse à 16:23:46Z.

Scripts :
- [`d12-rv-envoi2.sh`](../d12-rv-envoi2.sh), le pilote sur l'hôte ;
- [`d12-rv-chroot-vm.sh`](../d12-rv-chroot-vm.sh), exécuté en root dans la VM ;
- [`d12-rv-racine-vm.sh`](../d12-rv-racine-vm.sh), exécuté par le compte `replay`, sans sudo.

Le conseiller les a relus après `b08cc69d`. Retouches faites ensuite, **non relues** :
- après C2, le `sources.list` du chroot bâti et le `umask` sont affichés, pour le diagnostic ;
- le pilote rend un KO si le dossier de l'hôte n'est pas effacé.

Essais locaux :
- C1 à C4 avec une doublure de mmdebstrap : cas nominal, `.deb` hors liste, paquet manquant ;
- le crochet `sources.list`, joué avec les vraies valeurs : fichier identique à celui du crochet de la tâche (ligne 180) ;
- `racine` avec une doublure de sqv : cas nominal, chroot sans Go différent (aucune copie, dossier effacé), tar avec Go déjà présent (refus). Le premier essai a échoué sur `tar` sous `unshare -r` : l'archive factice appartenait à l'uid 1000. Avec le propriétaire 0, comme l'archive de go.dev passée à la 07d, le cas nominal tient.

**Écarts d'accord**, gestes absents de la boîte de la question :
- la copie de la liste dans `/home/replay/d12rv/liste.txt` (scp) et la relecture de son sha256 ;
- le dossier vide `~/.cache/supply-chain-poc/16/rv`, qui reste sur l'hôte.

Si `chroot` échoue avant mmdebstrap (sudo, réseau), la relance demandera d'effacer `/home/replay/d12rv`. Ce sera annoncé et demandé, jamais contourné.

### Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| RV-9 | mmdebstrap rend 0 | haute |
| RV-10 | C1 : au moins un `.deb` dans le cache, **aucun hors liste** par sha256 ; le nombre est relevé, sans critère | haute. À S6b, le crochet n'a vu que 63 `.deb` pour 122 paquets installés ([`s6b-chroot.log`](../../06-deb-sbuild/resultats/s6b-chroot.log), ligne 93) |
| RV-11 | C2 : chroot **égal à `233a2b4f`**, 439 498 240 octets | **moyenne-haute**. L'écart d'apt a déjà été sans effet une fois : la graine (apt 3.0.3) a rebâti au bit près `627a3614`, bâtie par l'amorce (apt 3.0.4), mmdebstrap compris ([`v-predictions.md`](../auto-amorcage/v-predictions.md), lignes 27 et 142). Les sources passent en http au lieu de `file://`, comme à S6b, où le chroot était sorti identique. Le crochet `rmdir` de la plateforme n'a laissé aucun dossier : aucune ligne « W: points de montage » dans [`d12-b-build.log`](d12-b-build.log). Reste non relue la révision Debian de mmdebstrap côté graine |
| RV-12 | C3 : 141 paquets installés, `nom=version` égaux à la liste | haute |
| RV-13 | C4 : témoin refusé sur la signature | haute (même geste qu'à S6b) |
| RV-14 | Les URL que journalise mmdebstrap sont toutes sur `snapshot.debian.org` (relevé). Le compte complet des requêtes n'est **pas mesuré** | — |
| RV-15 | `racine` : archive Go acceptée (sha256 `9849f4e0`, signature `.asc` de la clé de Google) | haute (même archive qu'à la 07d) |
| RV-16 | Chroot avec Go **égal à `a63a4833`**, 684 625 920 octets | conditionnée à RV-11 |
| RV-17 | Couche recalculée **égale à `1690067a`** | conditionnée à RV-16 |
| RV-18 | Plus de 9 Go libres sur `/` de la VM après l'envoi. `~/s6b` inchangé : **non mesuré** (aucun chemin de `~/s6b` dans les trois scripts ; pas de relecture hors de la boîte) | haute |

**Si RV-11 échoue**, l'envoi s'arrête après C4, sans `racine`. Le chroot et ses listes restent dans la VM. La suite (diagnostic par tirage de la couche de la plateforme, ou autre voie) est une décision du propriétaire.

## Envoi 2, fait le 10/12/2026

| Étape | Journal | Heures | Résultat |
|---|---|---|---|
| `chroot` | [`d12-rv-chroot.log`](d12-rv-chroot.log) | 16:32:30Z à 16:33:43Z, code 0 | mmdebstrap 1.5.7 et apt 3.0.4 de la VM, 60 s. **Chroot bookworm identique à celui de la plateforme** : `233a2b4f`, 439 498 240 octets. 72 `.deb` au cache, tous dans la liste ; 141 paquets installés, égaux à la liste ; témoin refusé sur la signature |
| `racine` | [`d12-rv-racine.log`](d12-rv-racine.log) | 16:33:54Z à 16:34:03Z, code 0 | Archive go1.26.11 acceptée (sha256 `9849f4e0`, signature de la clé de Google, `EB4C1BFD…`). **Chroot avec Go égal à `a63a4833`** (684 625 920 octets), **couche égale à `1690067a`**, celle de `sbuild-debian12@5b257f00`. Dossier temporaire de l'hôte effacé |

Prédictions :
- **RV-9, RV-10, RV-12, RV-13, RV-15, RV-16 et RV-17 tenues.**
- **RV-11 tenue** : l'écart d'apt (3.0.4 contre 3.0.3) est resté sans effet, comme pour V.
- **RV-14** : les deux URL que journalise mmdebstrap sont sur `snapshot.debian.org`. Le compte complet des requêtes n'est pas mesuré.
- **RV-18** : 10 131 Mo libres à la fin. La part « `~/s6b` inchangé » n'est pas mesurée.

**Lecture** : le domaine de rejeu reconstruit, depuis l'instantané et l'archive de go.dev, la couche du chroot de l'image de build bookworm **au bit près**. L'envoi 3 pourra donc vérifier la provenance de `ca044da7` contre une racine bâtie dans le domaine.

**Laissé** :
- dans la VM, sous `/home/replay/d12rv` : les deux tars de chroot (environ 1,1 Go), les journaux de mmdebstrap, la liste et les listes de diagnostic ;
- sur l'hôte, le dossier vide `16/rv` (écart d'accord, déjà écrit).

`/var/tmp/d12rv-mm`, `temoin.tar` et les dossiers `racine` ont été effacés. La VM et son réseau restent démarrés.

## Envoi 3 : transport, vérification, répétition et essai de VSA (prédictions à sec, 10/12/2026)

Préparé sur « continue » (10/12), après l'envoi 2. Sans ssh, sans cluster, sans Zot. Modèles relus :
- [`rejeu-go-4.sh`](../../07d-deb-go126/rejeu-go-4.sh), lignes 159 à 317 : `transporter`, `verifier`, `transporter_r4`, `repetition`, `transporter_r5`, `vsa_essai` ;
- `rejeu/verifier_deb.py`, lignes 150 à 217, et `rejeu/rebuild_deb.sh`, lignes 1 à 60 ;
- le générateur [`rejeu-go-4-copie.py`](../../07d-deb-go126/rejeu-go-4-copie.py) ;
- les journaux `e9-transporter.log`, `e9-verifier.log` et `e9-repetition.log` de la 07d.

### Les copies, écrites après l'accord par un générateur

`d12-rv-copie.py` produira `rejeu-d12.sh` (fonctions de `v()` à `etape_lire_vsa` de `rejeu-go-4.sh`) et `rejeu-d12/` (`verifier_deb.py`, `rebuild_deb.sh`, `vsa_deb.py`, `politique-replay-deb12.md`). Il n'applique que des remplacements explicites, chacun compté exactement une fois ou un nombre fixé de fois, et journalise le diff avec la 07d. Les fichiers de la 07d ne sont pas touchés.

| Remplacement | Où | Pourquoi |
|---|---|---|
| deb `17cc214b` → `ca044da7`, dépôt `builds/sample-app-deb` → `builds/sample-app-deb12` | constantes | sujet jugé (lu dans [`d12-d2-build.log`](d12-d2-build.log), ligne 100) |
| invocation `c8945ca4…` → `aab5cf5e…` | constantes | uid de `d-16-d12-deb-1` (même journal, ligne 49) |
| `builds/builders/sbuild-debian13`, nom `sbuild-debian13` → `sbuild-debian12` | transport, `verifier_deb.py` | image de build déclarée (`5b257f00`) |
| `builds/fermetures/sample-app-deb` → `…/sample-app-deb12` | transport, `verifier_deb.py`, `rebuild_deb.sh` | recherche par **fin d'URI** : sans ce remplacement, l'entrée n'est pas trouvée |
| `--chroot=/opt/sbuild/trixie-amd64.tar --dist=trixie` → `bookworm` | ligne clé de `verifier_deb.py`, `rebuild_deb.sh` | seule ligne de recette qui change : diff de `construire-deb.signee.yaml` entre la 07d et la 16, lignes 12 (image) et 68 (sbuild), relu |
| `cc/opt/sbuild/trixie-amd64.tar` → `bookworm-amd64.tar` | `verifier_deb.py` | couche recalculée comme à `racine` |
| `/home/replay/s6b` → `/home/replay/d12rv`, `/var/tmp/s6b-r4` → `/var/tmp/d12rv-r4`, unité `s6b-repetition` → `d12rv-repetition`, `trixie-amd64-go.tar` → `bookworm-amd64-go.tar` | partout | chemins de RV |
| `~/.cache/supply-chain-poc/07d/e9` → `…/16/rv`, garde `vider` | hôte | dossier de RV |
| journaux `e9-*` → `d12-rv-*`, dossier `resultats` de la 16 | hôte | journaux de RV |
| dépôt de la VSA `builds/vsa/sample-app-deb` → `…/sample-app-deb12` ; politique et `vsa_deb.py` sous `rejeu-d12/` | envois 5 et 6 | lu par la porte (`vsa.sh`) |

Inchangés, et lus : `preparer-deb` est la même tâche (`588617b8`) ; Go du domaine `/opt/go1.26.10` ; `verifier.id` ; clé de Chains et chaîne de la TSA de la 08.

**Contrôle de sortie du générateur** : les comptes de remplacements ne voient pas ce qui manque à la liste. Après génération, le générateur exige donc **zéro occurrence restante**, dans `rejeu-d12.sh`, `verifier_deb.py`, `rebuild_deb.sh` et `vsa_deb.py`, en-têtes réécrits compris, de :
- `s6b`, `trixie`, `debian13`, `07d/e9`, `e9-`, `17cc214b`, `c8945ca4` ;
- `sample-app-deb` non suivi de `12`.

Faute de quoi, rien n'est écrit. Pour ce dessin, `rebuild_deb.sh`, `vsa_deb.py` et l'en-tête de `rejeu-go-4.sh` (lignes 24 à 39) de la 07d ont été lus en entier. **Correction** (après la relecture de `7c1d3053`) : `verifier_deb.py` ne l'avait été qu'en partie (lignes 31 à 40, 123, 150 à 198, et des grep). Sa **copie générée** a ensuite été lue en entier avant le lancement.

**Ce qui n'est pas un remplacement mécanique** :
- **En-tête de `rejeu-d12.sh`** : c'est du code neuf.
  - Aucune IP littérale : `ZOT` vient de `REG_HOTE` (`08-trust-plane/commun.sh`), `VM_IP` de `replay.sh` de la 10.
  - Les deux adresses sont masquées dans les journaux.
- **Clone de Forgejo** : la 07d clonait avec la configuration git de l'hôte. La copie **change** ce point, selon la règle « git sans configuration de l'hôte » : `GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null`, `http.sslCAInfo` sur la CA du PoC, `GIT_TERMINAL_PROMPT=0`.
- **Politique `politique-replay-deb12.md`** : c'est un texte rédigé, pas une copie mécanique.
  - Sa ligne 94 de la 07d dit la racine « non reconstruite », ce qui est faux pour bookworm. La racine a été reconstruite dans le domaine le 10/12 (envoi 2) et sera revérifiée par son sha256.
  - Sa section 4 bis promettait `rejeu-go-4.sh` dans `verifier.version`, alors que `vsa_deb.py` ne l'y met pas : c'est l'écart 4 bis, gardé en réserve à la clôture de la 07d. La politique de RV ne le répète pas. Elle dit ce que `verifier.version` contient vraiment (`verifier_deb.py`, `rebuild_deb.sh`, `vsa_deb.py`, versions de sbuild, mmdebstrap, dpkg-dev et Go). Le sha256 de `rejeu-d12.sh` reste dans les journaux.
  - Le brouillon sert à `vsa_essai`, non figé. **Il te sera montré avant l'envoi 5**, qui le fige par la poussée.

**Essais locaux du 10/12** (sans réseau) :
- les 5 lignes clés de `construire-deb`, avec la ligne `sbuild` remplacée, sont toutes trouvées dans le script désindenté de `debian12/taches/construire-deb.signee.yaml` ;
- la table des noms de la copie retrouve les **7 entrées** dans les URI de [`d12-d2-build.log`](d12-d2-build.log), lignes 146 à 157 : `588617b8`, `68e0ae70`, `bde403c3`, `5b257f00`, `2ba7f426`, `50dc73f7`, `5ab82372`.

**Clés du vérificateur** : `chains-cle-publique.pem` et `tsa-chaine.pem` de la 08 datent du commit `752d2902` (2026-12-01T19:56:31Z), après le rejeu de zéro. D2 a vérifié avec cette même clé les 2 enveloppes de `ca044da7` (`d12-d2.sh`, ligne 31 ; `d12-d2-build.log`, ligne 135). La porte de S a vérifié 2 bundles horodatés sur 2 (`d12-s-porte.log`, ligne 11).

### Après l'accord : générateur, copies et contrôles (10/12/2026)

« Lancer l'envoi 3 (Reco.) » : question à 17:04:56Z, réponse à 17:25:11Z.

**Fichiers écrits**
- [`d12-rv-copie.py`](../d12-rv-copie.py), qui a produit [`rejeu-d12.sh`](../rejeu-d12.sh) à partir de [`rejeu-d12-entete.sh`](../rejeu-d12-entete.sh), du corps de la 07d et de [`rejeu-d12-pied.sh`](../rejeu-d12-pied.sh), ainsi que [`rejeu-d12/`](../rejeu-d12/). Les remplacements et le diff sont dans [`d12-rv-copie.diff`](d12-rv-copie.diff). Le contrôle de sortie compte 0 occurrence interdite.
- La politique en brouillon, [`rejeu-d12/politique-replay-deb12.md`](../rejeu-d12/politique-replay-deb12.md).

**Commits et relecture**
- Premier commit : `7c1d3053`, relu par le conseiller.
- Retouches faites ensuite, **non relues** :
  - `DOCKER_CONFIG` vide exporté par le pied, comme `anon()` de `d12-d2.sh`, pour garantir des lectures anonymes. `~/.docker/config.json` est absent sur l'hôte ; `pousser_vsa` passe ses identifiants par `--registry-config`.
  - Régénération après l'effacement, annoncé, des copies non commitées. Le `git diff` ne montre que les 4 lignes voulues.
- Une première génération a été refaite pour corriger SC2337 : `grep -q` en bout de tube dans les deux contrôles de poussée de l'étape `vsa`.
- **SC2336** (`cp -r`) : hérité dans `rebuild_deb.sh`, laissé, car c'est le miroir de la recette signée.

**Contrôles locaux, sans réseau, sur les copies générées elles-mêmes**
- `rejeu-d12.sh` sans argument : sort sur « usage », code 2, sans rien écrire.
- Sujet `ca044da7` et invocation `aab5cf5e…` : chacun lu sur une seule ligne du journal de D2.
- Motifs de `construire-deb` : 5 sur 5 trouvés dans la tâche bookworm signée. `preparer-deb` est la même tâche (`588617b8`) que celle dont la 07d a vérifié les motifs.
- Table `noms` : 7 entrées.
- `sed` de la répétition sur la copie de `rebuild_deb.sh` : 2 lignes retirées.
- CA `~/.cache/supply-chain-poc/10/ca-poc.crt` : égale (`35d99c16…`) à celle de la 08 (`08/pki/ca-poc.crt`) que D2 a employée.

**Écarts d'accord**, gestes absents de la boîte de la question :
- `rm -rf` sans sudo de `/home/replay/d12rv/r3` et `r5`, hérité de la 07d. C'est sans effet aujourd'hui : les dossiers sont absents.
- Le dossier `~/.cache/supply-chain-poc/16/rv/anonyme` (configuration vide), qui reste sur l'hôte.

**Politique, à corriger avant l'envoi 5** (sans bloquer l'envoi 3) :
- « relevés avant chaque envoi » est faux : seul l'envoi 1 a relevé les outils, et `uidmap` a changé depuis le 30/11 ;
- les journaux portent HEAD et le sha256 du pilote, pas celui des scripts du chroot et de la racine ;
- l'`invocationId` `aab5cf5e` sera nommé dans la question de l'envoi 5.

### Ce que fera l'envoi 3 (boîte de la question)

**`transporter`** : sur l'hôte.
- Lecture anonyme du **vrai Zot** par oras, avec la CA du PoC :
  - le deb `ca044da7` et son `.att` ;
  - `oras repo tags` de **tout** le dépôt `horodatage/bundles`, puis les bundles dont l'étiquette commence par le digest du deb ;
  - les sept entrées nommées par la provenance de l'invocation `aab5cf5e`, lue **non vérifiée**, pour le transport seulement ;
  - de l'image de build, le manifeste seul.
- Clone `--mirror` de `workspace/sample-app.git` sur **Forgejo** (port 3000 de l'adresse du registre), sans configuration git de l'hôte, mis en bundle git.
- Ces lectures de Zot et de Forgejo laissent une trace dans Loki ; aucune requête Grafana n'est faite dans cet envoi.
- Copie dans `~/.cache/supply-chain-poc/16/rv/transport`, puis un tar envoyé par `scp` dans `/home/replay/d12rv/r3`. Le dossier de l'hôte est ensuite effacé (garde à chemin littéral).

**`verifier`** : dans la VM, compte `replay`, sans sudo. La copie de `verifier_deb.py` vérifie :
- la signature de Chains et le sujet ;
- le jeton de la TSA ;
- les digests des entrées ;
- les lignes clés des deux recettes ;
- le Go d'`outils-prefetch` ;
- la couche du chroot du domaine (`bookworm-amd64-go.tar`) face à la dernière couche du manifeste déclaré.

Elle écrit `r3/verifie.txt`.

**`repetition`** : dans la VM, **lien établi**, non comptée.
- **sudo** : `rm -rf --one-file-system` de `/home/replay/d12rv/r4` et de `/var/tmp/d12rv-r4` (chemins littéraux, absents à ce jour d'après le relevé de l'envoi 1).
- Copie de `rebuild_deb.sh` sans l'attente de 20 s ni le refus de porteuse (deux lignes, comptées).
- `sudo systemd-run --uid=replay --wait` : reconstruction du deb hors pod, à partir des entrées vérifiées.

**`vsa_essai`** : dans la VM, sous `unshare -rn`. **Rien n'est signé.**
- `vsa_deb.py` est lancé sur la politique de l'arbre de travail (non figée) et sur le résultat de la répétition.
- La clé est contrôlée par sa présence seulement (`test -s`).

**Ce que l'envoi ne fait pas** : aucune écriture dans Zot ou dans Forgejo, aucune signature, rien dans le cluster ni dans Grafana, pas de virsh, et `~/s6b` n'est pas touché.

**Laissé** : dans la VM, `/home/replay/d12rv/r3` (entrées transportées, de l'ordre de 350 Mo à la 07d), `r4` et `/var/tmp/d12rv-r4` (arbre de la répétition), et `r5`. La VM reste démarrée.

### Relecture

Le conseiller a relu ces prédictions après `a999b2fb`. Retouches faites ensuite, **non relues** :
- contrôle de sortie du générateur ;
- lecture complète des fichiers de la 07d ;
- clone de Forgejo sans configuration git de l'hôte ;
- politique rédigée (ligne 94, écart 4 bis), à te montrer avant l'envoi 5 ;
- essais locaux des motifs et de la table ;
- clés du vérificateur ;
- RV-19 en « au moins 2 » ;
- boîte complétée (`oras repo tags`, sudo, Loki).

### Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| RV-19 | `transporter` : 7 entrées lues ; **au moins 2** bundles horodatés, nombre relevé (horodatage de 0 à 2 en D2) ; manifeste de `sbuild-debian12@5b257f00` seul ; archive transportée de l'ordre de 350 Mo | haute (07d : 7 entrées, 354 Mo ; table essayée en local) |
| RV-20 | `verifier` : `ko=0`. Provenance de l'invocation `aab5cf5e` signée par Chains, de sujet `ca044da7`, horodatée ; entrées égales (`bde403c3`, `588617b8`, `5b257f00`, `68e0ae70`, `2ba7f426`, `50dc73f7`, `5ab82372`) ; lignes clés tenues ; Go d'`outils-prefetch` go1.26.10 ; couche du chroot du domaine égale à `1690067a` | haute (couche : envoi 2 ; clés postérieures au rejeu de zéro, déjà employées en D2 ; motifs et table essayés en local) |
| RV-21 | `repetition` : verdict `PASSED`, deb `sample-app_1.0.0-4~deb12u1_amd64.deb` égal à `a572a077` (2 049 112 octets), layout égal à `ca044da7` | moyenne-haute (07d : PASSED ; chroot du domaine identique ; recette identique à une ligne près) |
| RV-22 | `vsa_essai` : code 1, exactement 2 KO (lien établi au départ et à la fin), délai de 24 h tenu, `go1.26.10`, aucun énoncé écrit, 3 fichiers de clé présents | haute (même geste qu'à la 07d) |
| RV-23 | Plus de 8 Go libres dans la VM à la fin | moyenne (taille de l'arbre de répétition non relevée) |
| RV-24 | Aucune écriture hors de l'hôte, de `/home/replay/d12rv` et de `/var/tmp/d12rv-r4` | haute |

**Si RV-20 échoue**, la répétition n'est pas lancée. Si RV-21 échoue, l'arbre de la répétition est gardé pour un diagnostic (diffoscope, comme la 10), et la suite revient au propriétaire.

## Envoi 3, passage 1 de `transporter` : arrêté, Zot injoignable (10/12/2026)

[`d12-rv-transporter-passage1.log`](d12-rv-transporter-passage1.log), de 17:32:51Z à 17:32:54Z, code 1.
- **Erreur** : la première lecture, celle du manifeste de `ca044da7`, échoue sur `dial tcp [adresse du registre]:5000: connect: no route to host`.
- **Ce qui n'a pas été fait** : rien n'a été lu dans Zot, rien n'a été copié vers la VM, ni `verifier`, ni `repetition`, ni `vsa_essai` n'ont tourné.
- **Ce qui reste sur l'hôte** : `~/.cache/supply-chain-poc/16/rv/transport`, avec un layout vide créé par oras. Il n'est pas effacé.

**Lecture locale de l'hôte** à 17:33:12Z (`ip route get`, `ip -br addr`, `ip neigh`), sans aucun paquet émis. C'est un **écart d'accord** : ces commandes ne figuraient pas dans la boîte de la question.
- la route vers le registre passe par `virbr-scpoc`, et ce pont est actif ;
- `sc-replay` est joint par `virbr-screplay`, un autre pont ;
- l'entrée ARP du registre est en échec (`FAILED`). **Mesuré** : personne ne répond à l'ARP pour l'adresse du registre. **Déduit**, et non mesuré : `sc-stockage` n'a plus cette adresse, ce qui ne dit pas que la VM est arrêtée.

Les interfaces des quatre VM existent toujours (`vnet4` à `vnet7`) : c'est un **indice** que les quatre qemu tournent, pas une mesure.

**Lectures locales complémentaires**, à 17:36:17Z, sous l'accord du 18/11 (sans réseau, sans sudo, sans cluster) :
- `/` de l'hôte : 32 547 Mo libres (81 %) ;
- mémoire : 15 266 Mo disponibles, aucune pagination ;
- baux DHCP du réseau du PoC (`/var/lib/libvirt/dnsmasq/virbr-scpoc.status`, lisible sans sudo) : **2 baux seulement**, ceux de `sc-build` et de `sc-confiance`. Celui de `sc-stockage` est **absent**.

C'est le même tableau que le **précédent du 03/12** (brique 17) : `sc-stockage` avait perdu son bail DHCP après une mise à jour automatique qui avait redémarré `systemd-networkd` ; les deux autres VM l'avaient retrouvé aussitôt ; la cause n'a pas été établie ; un redémarrage ACPI avait rétabli le service. Ni le disque ni la mémoire de l'hôte ne l'expliquent ici. La cause n'est pas lue : RV n'est ni mis en cause, ni écarté. Une autre session peut aussi avoir touché la VM. À 16:14:17Z, les trois VM du cluster tournaient : `demarrer` les avait relevées sous les identifiants 6, 7 et 8.

**Arrêt** : la suite de l'envoi 3 attend la décision du propriétaire. La VM `sc-replay` et son réseau restent démarrés.

## Incident : état lu (envoi A, 10/12/2026)

Accord « Lire l'état (Reco.) » : question à 17:36:51Z, réponse à 17:40:56Z. Lectures seules, à 17:41:06Z, sorties recopiées ici (adresses et MAC masquées) :

- **`virsh domstate --reason`** : `sc-confiance`, `sc-build`, `sc-stockage` et `sc-replay` sont tous « en cours d'exécution (démarré) ». La VM `sc-stockage` tourne donc.
- **`virsh net-dhcp-leases supply-chain-poc`** : 2 baux, `sc-confiance` (expiration 19:29:16, heure locale) et `sc-build` (19:15:12). **Aucun bail pour `sc-stockage`.**
- **`kubectl get nodes`** (condition `Ready` et sa dernière transition) :
  - `sc-build` : `True` depuis le 2026-12-01T14:41:55Z ;
  - `sc-confiance` : `True` depuis le 2026-12-09T19:45:50Z ;
  - **`sc-stockage` : `Unknown` depuis le 2026-12-09T19:45:36Z.**

**Lecture** :
- `sc-stockage` a perdu le contact avec le plan de contrôle le **09/12 vers 19:45Z**, environ 20 h 30 avant le démarrage de `sc-replay` (10/12, 16:14:09Z). RV n'en est donc pas la cause.
- `sc-confiance` a une transition de `Ready` 14 s plus tard, le même soir. Sa cause n'est pas lue.
- Le tableau reste celui du 03/12 : VM en marche, sans bail DHCP.

**Conséquences, déduites et non mesurées** :
- depuis le 09/12 au soir, Zot, Forgejo, Grafana et Loki ne répondent sans doute pas ;
- les CronJobs qui écrivent dans Zot ont sans doute échoué, dont l'horodatage et le scan planifié du 10/12 à 13:15 UTC (réserve « scan planifié » de S) ;
- l'audit de cette période manque probablement dans Grafana.

Le remède fera l'objet d'un second envoi.

## Incident, envoi B : redémarrage de `sc-stockage` (prédictions écrites à sec le 10/12/2026)

Modèle : le précédent du 03/12 (brique 17), [`sc-stockage-diagnostic.log`](../../17-hermeticity-trace/resultats/sc-stockage-diagnostic.log), relu dans le dépôt. On avait alors fait un redémarrage ACPI de l'invité, sans repli, puis des contrôles par ssh avec la clé de la 08 (services et disque), et lu le nœud, Zot et Grafana depuis l'hôte. La cause avait ensuite été lue dans le journal du démarrage précédent et dans l'historique d'apt. Le 03/12, ssh était revenu 47 s après le redémarrage.

**Remède et cause sont séparés.** Le redémarrage rétablit le service ; il ne corrige rien de durable. La cause n'a pas été établie le 03/12, ni ici. Un indice : `sc-confiance` a une transition de `Ready` 14 s après `sc-stockage`, ce qui suggère un événement commun aux VM ou à l'hôte, sans le prouver. Le correctif durable (configuration du réseau ou des mises à jour des VM) est une décision à part, après la cause.

**Ce que fera l'envoi B** (script écrit après l'accord, commité, relu, recommité) :
1. `virsh -c qemu:///system reboot sc-stockage` (ACPI), **sans `destroy` ni `reset` de repli**. Si la VM ne revient pas dans le délai : arrêt et question.
2. Attente, bornée à 300 s, du bail DHCP (`virsh net-dhcp-leases supply-chain-poc`), puis du ssh de `sc-stockage` (clé et `known_hosts` de la 08, par script).
3. Contrôles de la 17, par ssh, sans sudo :
   - heure du démarrage ;
   - `systemctl is-active` de rke2-agent, zot, forgejo, grafana-server, loki, alloy et prometheus ;
   - unités en échec ;
   - `df` de `/` ;
   - `uname -r`.
4. Depuis l'hôte :
   - nœud `Ready` (`kubectl get nodes`), attendu en 300 s au plus ;
   - Zot `/v2/` et Grafana `/api/health` en HTTP 200 (lecture anonyme) ;
   - Zot sert encore `builds/sample-app-deb12@ca044da7` (lecture anonyme du manifeste).
5. Cause, en lecture par ssh, sorties masquées :
   - journal du démarrage précédent (`journalctl -b -1`), du 09/12 à 19:15Z au 09/12 à 20:15Z, filtré sur le réseau, le DHCP, les mises à jour et le kubelet ;
   - historique d'apt depuis le 03/12.

`sc-replay` reste démarrée : elle n'est pas en cause, et l'envoi 3 en a besoin. Son arrêt reste possible sur demande. Le cluster est partagé avec d'autres sessions : ce redémarrage les touche aussi.

| N° | Prédiction | Confiance |
|---|---|---|
| B-1 | `reboot` accepté ; ssh de `sc-stockage` revenu en moins de 180 s | haute (03/12 : 47 s) |
| B-2 | Bail DHCP de `sc-stockage` revenu ; nœud `Ready=True` en moins de 300 s | haute |
| B-3 | rke2-agent, zot, forgejo, loki, alloy et prometheus actifs ; grafana-server comme le 03/12 (inactif comme unité, Grafana servi tout de même) ; aucune unité en échec | moyenne |
| B-4 | Zot `/v2/` et Grafana `/api/health` en 200 | haute |
| B-5 | Zot sert toujours le manifeste de `ca044da7` : données sur disque intactes | haute |
| B-6 | Le journal du 09/12 vers 19:45Z montre un événement de réseau (DHCP ou networkd), précédé ou non d'une mise à jour automatique ; le noyau peut avoir changé au redémarrage | basse (cause inconnue) |

**Script** : [`d12-rv-incident.sh`](../d12-rv-incident.sh), écrit après « Redémarrer (Reco.) » (question à 17:44:50Z, réponse à 18:26:32Z).
- Premier commit `1f3d937d`, relu par le conseiller.
- Retouches faites ensuite, **non relues** :
  - trois étapes à journal séparé : `redemarrer`, `controler`, `cause` ;
  - **garde** : aucun reboot si le bail est revenu ou si le nœud est `Ready` ;
  - `--mode acpi` ;
  - contrôles placés après `Ready`, avec une reprise HTTP de 120 s ;
  - masquage des lignes `jeton|token`, de l'IPv6 et des MAC ;
  - journal système illisible sans sudo : écrit tel quel, sudo jamais ajouté.
- Essais locaux à doublures de `virsh`, `ssh`, `kubectl` et `curl` :
  - VM déjà rétablie : refus, aucun reboot ;
  - bail absent : code 1, rien forcé ;
  - cas nominal : code 0, un seul reboot.
- Essai du masquage sur un échantillon : adresse, ligne à « token », `fe80::…` et MAC masqués, heure intacte.
- **Limite** : aucune requête Loki n'est dans la boîte, et aucune n'est ajoutée.

**Conséquences pour S et RV** :
- **Scan planifié** : celui du 09/12 à 13:15 UTC précède la panne et sera lisible ensuite ; celui du 10/12 est tombé dedans.
- **Porte** : elle ne refuse un deb qu'après 7 jours sans scan (`d12-s-predictions.md`, ligne 111). Le dernier scan connu de `ca044da7` date du 08/12 ; la règle tient donc au moins jusqu'au 15/12.
- **Audit** : le trou dans Loki depuis le 09/12 au soir ne se rattrape pas.
- **Reprise de RV** : `transporter` repartira ensuite avec un journal neuf. Son `vider` initial efface le layout vide gardé sur l'hôte.

## Incident, envoi B : fait le 10/12/2026

| Étape | Journal | Heures | Résultat |
|---|---|---|---|
| `redemarrer` | [`d12-rv-incident-redemarrer.log`](d12-rv-incident-redemarrer.log) | 18:31:28Z à 18:32:03Z, code 0 | Garde passée (aucun bail, `Ready=Unknown`). `reboot --mode acpi`, bail et ssh revenus en 24 s, nœud `Ready` 11 s après. **B-1 et B-2 tenues** |
| `controler` | [`d12-rv-incident-controler.log`](d12-rv-incident-controler.log) | 18:32:11Z, code 0 | Zot `/v2/`, Grafana `/api/health` et manifeste de `ca044da7` en 200 : **B-4 et B-5 tenues**. B-3 en **écart partiel** : `rke2-agent` était encore « activating » à la lecture, 25 s après le démarrage, alors que le nœud était `Ready` ; les autres services sont comme le 03/12 (grafana-server inactif comme unité, Grafana servi). Aucune unité en échec, `/` à 53 %. Noyau **6.12.121** (6.12.118 avant) |
| `cause` | [`d12-rv-incident-cause.log`](d12-rv-incident-cause.log) | 18:32:16Z à 18:32:17Z, code 0 | **Journal système illisible sans sudo** (4 lignes visibles ; sudo non ajouté). Historique d'apt depuis le 03/12 : mises à jour automatiques le 05/12 (openssl) et le 08/12 à 06:49 (noyau 6.12.121, actif depuis ce redémarrage) ; **aucune le 09/12** |

**B-6 non tenue, cause non établie.** Aucune mise à jour d'apt ne précède la perte du 09/12 vers 19:45Z, à la différence du 02/12. Le journal qui la dirait demande sudo, ce qui est une décision du propriétaire. Un indice reste : `sc-confiance` change d'état 14 s après `sc-stockage`, ce qui pointe vers un événement commun aux VM ou à l'hôte, sans le prouver.

**Correctif durable** : décision à part, non prise. Deux pertes de bail sur `sc-stockage` en 8 jours.

**Reprise de RV** : `transporter` repart sous l'accord de l'envoi 3, avec un journal neuf.

## Envoi 3, fait le 10/12/2026 (après l'incident)

Fait sous l'accord « Lancer l'envoi 3 (Reco.) » (17:25:11Z), une fois `sc-stockage` rétablie.

| Étape | Journal | Heures | Résultat |
|---|---|---|---|
| `transporter` (passage 2) | [`d12-rv-transporter.log`](d12-rv-transporter.log) | 18:32:38Z à 18:32:43Z, code 0 | **RV-19 tenue** : 7 entrées, 2 bundles horodatés, manifeste seul de `sbuild-debian12@5b257f00`, 341 Mo dans `~/d12rv/r3`, dossier de l'hôte effacé |
| `verifier` | [`d12-rv-verifier.log`](d12-rv-verifier.log) | 18:32Z à 18:32:59Z, code 0 | **RV-20 tenue** : 45 OK, 0 KO ; 2 bundles vérifiés sur 2 (Chains, TSA) ; provenance `aab5cf5e`, `finishedOn` 2026-12-08T09:57:06Z ; entrées égales ; lignes clés tenues ; go1.26.10 ; couche du chroot du domaine égale à `1690067a` |
| `repetition` | [`d12-rv-repetition.log`](d12-rv-repetition.log) | 18:33:05Z à 18:34:15Z, code 0 | **RV-21 tenue** : entrées et chroot `a63a4833` revérifiés ; verrou de 167 paquets ; sbuild 66 s sans aucune requête apt ; deb `a572a077` (2 049 112 octets) ; **manifeste reconstruit `ca044da7` = sujet** ; `PASSED` (lien établi, non comptée) |
| `vsa_essai` | [`d12-rv-vsa_essai.log`](d12-rv-vsa_essai.log) | jusqu'à 18:34:27Z, code 0 | **RV-22 tenue** : refus sur exactement 2 KO (lien établi au départ et à la fin) ; délai tenu ; go1.26.10 ; `verificationResult` PASSED dans l'énoncé construit, non écrit ; 3 fichiers de clé présents. **Rien n'est signé** |

**RV-24 tenue** : aucune écriture hors de l'hôte, de `/home/replay/d12rv` et de `/var/tmp/d12rv-r4`. **RV-23** : la place libre de la VM n'a pas été relevée dans cet envoi (non mesurée).

**Lecture** : dans le domaine de rejeu, le deb bookworm se reconstruit au bit près, hors pod, à partir d'entrées vérifiées. Il reste trois envois :
- l'envoi 4, `rebuild` lien coupé, la seule reconstruction comptée pour la VSA ;
- l'envoi 5, une poussée git qui fige la politique, à corriger d'abord ;
- l'envoi 6, signature et poussée de la VSA.

**Laissé dans la VM** : `~/d12rv/r3`, `r4`, `r5` et `/var/tmp/d12rv-r4`. La VM reste démarrée.

## Envoi 4 : `rebuild` lien coupé (prédictions écrites à sec le 10/12/2026)

C'est la seule reconstruction comptée pour la VSA. Le script est `rejeu-d12.sh rebuild`, commité en `d55c2fc3`. Son empreinte, `337b46ff`, est celle qu'affiche l'en-tête de [`d12-rv-repetition.log`](d12-rv-repetition.log) : il n'a pas changé depuis la répétition. `rejeu-d12/rebuild_deb.sh` (`a5aae704`, commité en `7c1d3053`) est transporté tel quel, avec l'attente de 20 s et le refus de porteuse que la répétition retirait. Modèle : [`e9-rebuild.log`](../../07d-deb-go126/resultats/e9-rebuild.log) de la 07d.

**Ce que fait l'envoi**, dans l'ordre :
1. Par ssh (compte `replay`), lecture de `finishedOn` dans `~/d12rv/r3/verifie.txt`, puis refus s'il s'est écoulé moins de 24 h.
2. `sudo rm -rf --one-file-system` de `/home/replay/d12rv/r4` et de `/var/tmp/d12rv-r4`, puis copie de `rebuild_deb.sh` par scp. L'arbre de la répétition est donc remplacé ; ses résultats sont déjà archivés dans `d12-rv-repetition.log`.
3. Sur l'hôte : `virsh domiflist`, `domifstat`, `domif-getlink` et `domif-setlink … down` puis `up` sur l'interface de `sc-replay` du réseau `supply-chain-replay`. Un `trap` remet le lien en place si le script s'arrête.
4. Dans la VM : `sudo systemd-run --uid=replay` lance `rebuild_deb.sh` (unité `d12rv-rebuild`), puis l'hôte coupe le lien. Attente de 1 200 s lien coupé, lien rétabli, relecture de `resultat.txt` et de la fin de `rebuild.log`.

Aucune requête vers Zot, Forgejo ou un hôte externe, aucune commande `kubectl`, rien n'est signé. Le journal est `resultats/d12-rv-rebuild.log`. Le tout dure plus de 20 min : lancement en arrière-plan.

| N° | Prédiction | Confiance |
|---|---|---|
| RV-25 | Délai tenu : plus de 24 h depuis `finishedOn` (2026-12-08T09:57:06Z) | haute |
| RV-26 | `rebuild_deb.sh` transporté, empreintes locale et dans la VM égales | haute |
| RV-27 | Interface trouvée sur `supply-chain-replay`, lien relu `down` juste après la coupure | haute (07d) |
| RV-28 | Dans la VM : porteuse à 0 sur toutes les interfaces autres que `lo`, aucun refus ; `sortie_invite_debut` égal à `sortie_invite_fin` | haute (07d) |
| RV-29 | Mêmes valeurs qu'à la répétition : 5 entrées OK (`bde403c3`, `588617b8`, `2ba7f426`, `50dc73f7`, `5ab82372`), chroot `a63a4833`, verrou de 167 paquets, `vendor` go1.26.10 à 17 fichiers, sbuild en code 0 avec 0 ligne apt en http(s), deb `a572a077` (2 049 112 octets), **manifeste reconstruit `ca044da7` = sujet**, `verdict=PASSED` | haute (répétition identique au geste près ; même manifeste obtenu en D2, le build d'origine, et à la répétition) |
| RV-30 | Sur l'hôte : `tx_bytes` et `tx_packets` de l'interface inchangés pendant la coupure (OK). `rx` peut monter, comme à la 07d (trafic de l'hôte vers la VM) | haute |
| RV-31 | `fin` de `resultat.txt` antérieure au rétablissement. La répétition a duré 70 s ; ajouter 20 s d'attente laisse une marge de plus de 18 min | haute |
| RV-32 | ssh revenu après le rétablissement, bilan « PASSED, lien coupé, fini avant le rétablissement », code 0 | haute |
| RV-33 | Effets laissés : `~/d12rv/r4` et `/var/tmp/d12rv-r4` réécrits dans la VM, lien remis `up`, journal dans `resultats/`. Sur l'hôte, le pied refait `~/.cache/supply-chain-poc/16/rv` et réécrit `16/rv/anonyme/config.json` (configuration de registre vide), comme à chaque étape ; rien d'autre | haute |

**Si RV-28 échoue** (porteuse non nulle), `rebuild_deb.sh` refuse avant toute construction, et le lien est rétabli. **Si RV-29 échoue** sur le manifeste, l'arbre `/var/tmp/d12rv-r4` est gardé pour un diagnostic, et la suite revient au propriétaire. **Si RV-30 ou RV-31 échoue**, le script finit en code 1 ; aucune VSA ne peut s'appuyer sur ce passage.

**Si le ssh ne revient pas** dans les 120 s qui suivent le rétablissement, le script sort en code 1 sans avoir lu `resultat.txt`. Le résultat reste dans `~/d12rv/r4` : la suite est une relecture sur accord séparé, pas un second rebuild, et le journal est renommé en `-passage1`.

**Ordre avec la correction de la politique : libre.** `vsa_deb.py` lit dans `~/d12rv/r4` le verdict, le manifeste, la sortie, les porteuses, `fin_deb` et le sha256 de `rebuild_deb.sh` ; `etape_vsa` lit les lignes OK et le bilan de `d12-rv-rebuild.log`. Rien n'y dépend du texte de la politique, qui entre dans la VSA par son digest au commit poussé de l'envoi 5. Les corrections prévues de la politique (section 3, ligne 52, et section 4 bis, ligne 83) ne touchent pas `rebuild_deb.sh`.

Non relu avant l'envoi, par la règle des actions sur les VM : l'état actuel de `sc-replay` et de son lien. Le script le lit lui-même (`domiflist`, `domifstat`, ssh).

## Envoi 4, fait le 10/12/2026

Fait sous l'accord « Lancer l'envoi 4 (Reco.) » (question à 19:07:48Z, réponse à 19:16:38Z). Le lancement a eu lieu en arrière-plan, avec un maintien en éveil de l'hôte. Journal : [`d12-rv-rebuild.log`](d12-rv-rebuild.log), de 19:16:43Z à 19:36:46Z, code 0, HEAD `44ebfda8`, script `337b46ff`.

| N° | Mesure | Verdict |
|---|---|---|
| RV-25 | 3 439 min depuis `finishedOn` | tenue |
| RV-26 | `rebuild_deb.sh` : `a5aae704` sur l'hôte et dans la VM | tenue |
| RV-27 | Interface `vnet7` sur `supply-chain-replay`, lien coupé à 19:16:44Z, relu `down` | tenue |
| RV-28 | `porteuse_enp1s0=0`, aucun refus ; `sortie_invite_debut` = `sortie_invite_fin` (16 301 paquets, 1 673 146 octets) | tenue |
| RV-29 | 5 entrées OK (mêmes digests), chroot `a63a4833`, verrou de 167 paquets, `vendor` go1.26.10 à 17 fichiers, sbuild en code 0 en 61 s avec 0 ligne apt en http(s), deb `a572a077` (2 049 112 octets), **manifeste reconstruit `ca044da7` = sujet**, `verdict=PASSED` | tenue |
| RV-30 | Sur l'hôte, `tx` inchangés pendant la coupure (16 301 paquets, 1 673 146 octets) ; `rx` monte de 698 paquets (trafic de l'hôte vers la VM, comme à la 07d) | tenue |
| RV-31 | `fin` à 19:18:09Z, rétablissement à 19:36:44Z : 18 min 35 s de marge | tenue |
| RV-32 | ssh revenu ; bilan « PASSED, lien coupé, fini avant le rétablissement », code 0 | tenue |
| RV-33 | **Lu** : `~/d12rv/r4` réécrit (nouveau `resultat.txt`), journal dans `resultats/`, `16/rv` sur l'hôte ne contient que `anonyme/` (`config.json` non vide, relu après l'envoi). **Déduit, non relu** : lien remis `up` (retour du ssh), `/var/tmp/d12rv-r4` réécrit (ligne `arbre=`), rien d'autre écrit sur l'hôte | tenue en partie : lu tenu, le reste déduit |

Entre le relevé d'avant le lancement et celui de juste après la coupure, `tx` monte de 20 paquets : c'est le ssh du lancement, lien encore établi. La 07d montrait la même chose.

**Lecture** : le deb bookworm `ca044da7` se reconstruit au bit près dans le domaine de rejeu, **lien coupé**, à partir d'entrées vérifiées. C'est la reconstruction comptée pour la VSA. `timeVerified` vaudra `fin_deb`, soit 2026-12-10T19:18:09Z.

**Constat** : le commentaire d'`etape_vsa` dans `rejeu-d12.sh` nomme encore `rejeu-d12/politique-replay-deb.md` (nom local dans la VM). Le code, lui, lit `rejeu-d12/politique-replay-deb12.md` au commit figé et construit `policy.uri` sur ce chemin. Le script généré n'est pas retouché : son empreinte changerait.

**Préparation de l'envoi 5 (à sec)** : la politique perd sa mention « Brouillon … non figé », que `etape_vsa` refuserait. Sa section « Versions » est réécrite en première version.

**Politique validée par le propriétaire** : « Valider telle quelle » (question à 19:40:13Z, réponse à 19:40:18Z), pour le texte de `090533db`. Ce n'est pas l'accord de la poussée, demandée à part.

**Envoi 5 fait** : « Pousse » (question à 19:40:47Z, réponse à 19:40:50Z). `3bac8bcf` est poussé vers `origin/claude/focused-fermi-ul5y20` (`9db2f025..3bac8bcf`, 349 commits, `verif-push` à 328 = 328), et `ls-remote` est conforme (relu à 19:40:57Z). La politique est figée au commit `090533db`, inchangée jusqu'à `3bac8bcf` : c'est le `POLITIQUE_COMMIT` de l'envoi 6.

**Suite** : l'envoi 6, signature, poussée et lecture de la VSA, puis la porte et Grafana (prédictions dans la section suivante).

## Envoi 6 : VSA, poussée dans Zot, lecture, porte et Grafana (prédictions écrites à sec le 10/12/2026)

Préparé à sec à partir de 19:45:18Z, sans VM, sans ssh, sans Zot, sans cluster ni `kubectl`. Modèles : [`e9-vsa.log`](../../07d-deb-go126/resultats/e9-vsa.log), [`e9-pousser_vsa.log`](../../07d-deb-go126/resultats/e9-pousser_vsa.log), [`e9-lire_vsa.log`](../../07d-deb-go126/resultats/e9-lire_vsa.log) et [`e9-vsa-loki.log`](../../07d-deb-go126/resultats/e9-vsa-loki.log) de la 07d (relus), et l'étape `porte` de [`d12-s.sh`](../d12-s.sh) (lignes 393 à 408, relues).

**Pourquoi une poussée git d'abord** : `etape_vsa` refuse si HEAD n'est sur aucune branche distante ([`rejeu-d12.sh`](../rejeu-d12.sh), ligne 206). HEAD est `32c59bd8`, non poussé, et ce dessin ajoutera au moins un commit. La poussée sera demandée à part (« Pousse »), avec la liste de ce qui deviendra public, une fois le script de la porte écrit et relu.

**Ce que fera l'envoi**, dans l'ordre :
1. **Après l'accord, à sec** : écriture de `d12-rv-porte.sh` (étapes `porte` et `grafana`, sur le modèle de `d12-s.sh`), commit, relecture par le conseiller, recommit.
2. **Poussée git**, sur une question séparée.
3. `rejeu-d12.sh vsa`, avec `POLITIQUE_COMMIT=090533db`.
   - Sur l'hôte : `git show 090533db:…/politique-replay-deb12.md`.
   - Dans la VM, par ssh (compte `replay`) : `rm -rf` de `/home/replay/d12rv/r5`, puis copie de la politique et de `vsa_deb.py`.
   - Puis, sous `unshare -rn` : `vsa_deb.py`, `cosign attest-blob` par la clé du domaine (`~/vsa/cosign.key`, lue par cosign seulement), et `verify-blob-attestation`.
   - **Signature** sans journal de transparence ni horodatage (`signing-config` vide), comme à la 07d.
   - L'énoncé et le bundle sont copiés dans `resultats/`.
4. `rejeu-d12.sh pousser_vsa`, **poussée dans Zot** par le compte `poc-replay`, sur l'hôte. Le bundle est revérifié sous strace, et le sujet lu en anonyme. Deux blobs et un manifeste sont poussés **par digest** dans `builds/vsa/sample-app-deb12` : c'est **définitif**, car `poc-replay` n'a que `read` et `create` sur `builds/**` ([`zot.json`](../../08-trust-plane/stockage/zot.json)). Une relecture anonyme suit.
5. `rejeu-d12.sh lire_vsa` : quatre lectures anonymes de Zot par cosign, sous strace. Deux sont des témoins, avec la clé de Chains et la clé de VSA croisées.
6. `d12-rv-porte.sh porte` : **un Job de la porte** `porte-16-rv-bookworm-HHMMSS` dans l'espace `porte`, gardé. Il passe par `juger` de `politique.sh`, qui fait un `kubectl delete job --ignore-not-found` du même nom, puis un `create`. Un `kubectl create --dry-run=server` du même rendu le précède. Les images de la porte et des outils sont tirées de Zot par digest, celles qui sont déjà en service. Le conteneur `horodatage` vérifie les bundles de la TSA en lecture ; il n'y a aucun nouvel horodatage.
7. `d12-rv-porte.sh grafana`, au moins 5 min après la porte. Ce sont des requêtes de l'auditeur dans Loki, qui ne relèvent que des comptes :
   - `{noeud="sc-stockage", source="audit-zot"} |= "builds/vsa/sample-app-deb12" |= "poc-replay"`, dans la fenêtre de `pousser_vsa` ;
   - `{job=~".+"} |= "porte-16-rv-bookworm-"`, dans la fenêtre de `porte` (sélecteur de Q, comme S-13).

Ni Chains, ni l'affinity assistant, ni aucun hôte externe ne sont concernés, et aucun PipelineRun n'est lancé.

| N° | Prédiction | Confiance |
|---|---|---|
| RV-34 | `vsa`, gardes : `090533db` sur `origin/claude/focused-fermi-ul5y20`, HEAD poussé (après l'étape 2), `vsa_deb.py` non modifié, lignes OK et bilan de `d12-rv-rebuild.log` présents, manifeste du journal égal au sujet, aucune mention de projet dans la politique figée | **mesurée à sec, sauf HEAD poussé** (entre 19:45:18Z et 19:48:16Z, voir ci-dessous) |
| RV-35 | `vsa_deb.py` sans KO. L'énoncé porte : `sbuild` 0.89.3+deb13u4, `mmdebstrap` 1.5.7-1+deb13u1, `dpkg-dev` 1.22.22, `go` go1.26.10 ; `verifier_deb.py` `9f0d2fb4`, `rebuild_deb.sh` `a5aae704`, `vsa_deb.py` `51246e9d` ; `timeVerified` 2026-12-10T19:18:09Z ; `resourceUri` `oci://sc-stockage.poc.test:5000/builds/sample-app-deb12@sha256:ca044da7…` ; `policy.uri` `https://github.com/gigi206/supply-chain/blob/090533db/poc/bricks/16-matrice-complete/rejeu-d12/politique-replay-deb12.md`, digest `0cd7d1d6` ; `inputAttestations` `horodatage/bundles@sha256:22763551…` ; `PASSED`, `POC_REPLAY_BIT_IDENTIQUE`, `slsaVersion` 1.2 | haute : les valeurs de l'essai, sauf `rebuild_deb.sh` (celui du rebuild, non celui de la répétition), `timeVerified` et la politique (digest calculé à sec par `git show 090533db:… \| sha256sum`) |
| RV-36 | Signature : `signing-config` vide en code 0, `attest-blob` en code 0, `verify-blob-attestation` par la clé du domaine « Verified OK » ; bundle v0.3, `tlog` None, horodatage None, énoncé identique ; copies archivées aux mêmes sha256 que dans la VM | haute (07d) |
| RV-37 | `pousser_vsa` : bundle revérifié sur l'hôte (code 0, aucune connexion hors de Zot) ; sujet lu dans Zot au digest `ca044da7` ; deux blobs et un manifeste poussés ; dans `builds/vsa/sample-app-deb12`, un referrer du deb (le bundle) et aucune étiquette ; referrers et étiquettes de `builds/sample-app-deb12` inchangés ; « bilan : tout OK » | haute (07d) |
| RV-38 | `lire_vsa` : VSA acceptée par la clé de VSA, refusée par la clé de Chains ; provenance refusée par la clé de VSA, acceptée par la clé de Chains (témoin, au moins 1 vérifiée ; le nombre n'est pas prédit) ; chaque commande ne se connecte qu'à Zot ; « bilan : tout OK » | haute (07d) |
| RV-39 | Porte : `ec` en succès sans violation, horodatage `ok`, **VSA `ok`, 1/1 retenue** dans `…/builds/vsa/sample-app-deb12`. À S-12, la VSA était le seul refus | haute pour la VSA (`vsa.sh`, lignes 36 à 45 : sujet, `verifier.id`, `PASSED`) |
| RV-40 | Porte, scan : `ok`, d'où le Job en succès | haute, avec une réserve : le dernier scan n'est pas relu, et le passage du CronJob du 10/12 à 13:15Z tombait pendant l'incident de `sc-stockage`. Mais la règle admet un scan de 7 jours au plus, compté depuis maintenant (`scan_age_max_jours`, [`scan.rego`](../../07a-sbom-grype/politique/porte/scan.rego), ligne 101), et une base construite 3 jours au plus **avant le scan**, pas avant maintenant (`base_age_max_jours`, lignes 114 à 124). Le scan du 08/12, admis à S-12, a moins de 7 jours. Un refus du scan ferait échouer le Job sans toucher au verdict de la VSA, mesuré à part |
| RV-41 | Grafana : au moins une ligne pour chacune des deux requêtes | haute pour l'audit de Zot (07d) ; moyenne pour le Job (non relu depuis S-13) |
| RV-42 | Effets laissés. **VM** : `~/d12rv/r5` réécrit (politique, `vsa_deb.py`, `enonce.json`, `vsa.bundle.json`, `vide.json`), rien d'autre. **Zot** : deux blobs et un manifeste dans `builds/vsa/sample-app-deb12`, définitifs. **Cluster** : le Job `porte-16-rv-bookworm-HHMMSS` et son pod, gardés. **Hôte** : `16/rv/anonyme` refait, `16/rv/pousser`, `politique`, `r5` et `lire.*` effacés, le dossier de journaux du Job de la porte sous `~/.cache/supply-chain-poc/16/rv-porte`. **Dépôt** : journaux `d12-rv-{vsa,pousser_vsa,lire_vsa}.log`, `d12-rv-vsa-enonce.json`, `d12-rv-vsa.bundle.json`, `d12-rv-vsa-manifeste.json`, `d12-rv-porte-{porte,grafana}.log` | haute |

**Gardes mesurées à sec** (entre 19:45:18Z et 19:48:16Z, sur l'hôte, sans réseau) :
- la politique figée (`git show 090533db:…`) ne porte aucune des quatre mentions de projet (0 ligne) ;
- `d12-rv-rebuild.log` porte une fois chacune des lignes `OK   sortie de la VM inchangée`, `OK   rebuild terminé` et `bilan : PASSED`, et `manifeste_reconstruit=` égal au sujet (deux lignes exactes) ;
- `090533db` est sur `origin/claude/focused-fermi-ul5y20` ;
- pour `pousser_vsa` : les deux copies de la CA du PoC sont égales, le mot de passe de `poc-replay` est présent (non lu), `vsa-cle-publique.pem` et `chains-cle-publique.pem` sont présents.

**Ordre à tenir** : aucun commit entre la poussée git et `vsa`, car la garde de HEAD (ligne 206) refuserait. `git branch -r --contains HEAD` est relu juste avant `vsa`, et toute consignation attend la fin de l'envoi.

**Fenêtre de Grafana** : `rejeu-d12.sh` n'écrit pas de `fenetres.tsv`. `d12-rv-porte.sh grafana` tirera la fenêtre de `pousser_vsa` des lignes d'en-tête et `# fin` de `d12-rv-pousser_vsa.log`, et celle de la porte de son propre journal.

**Dépôt public** : avant de commiter les journaux de l'envoi 6, un grep d'IPv4 les relit. Le pied ne masque que Zot et la VM ; une ligne KO de `connexions` afficherait d'autres adresses.

**Branches d'échec** :
- Si une garde de `vsa` refuse, rien n'est signé et la suite revient au propriétaire.
- Si `pousser_vsa` s'arrête après un blob, les blobs orphelins restent dans Zot, sans manifeste. Le journal est alors renommé en `-passage1` avant toute reprise, et la reprise est demandée.
- Si la porte refuse la VSA, rien n'est retouché et la question revient au propriétaire.
- Si le scan seul refuse, c'est consigné tel quel. La VSA reste jugée sur sa propre ligne, et aucun scan n'est relancé sans accord.

Non relus avant l'envoi, par la règle des actions sur les VM et du cluster : l'état de `sc-replay`, celui de `~/d12rv/r4`, l'état du CronJob de scan et celui de Zot.

### Envoi 6 : accord et script (10/12/2026)

**Accord** : « Lancer l'envoi 6 (Reco.) » (question à 19:48:33Z, réponse à 19:50:51Z). La question nommait le lancement : `vsa`, `pousser_vsa`, `lire_vsa`, la porte et Grafana partent juste après la poussée git, sans nouvelle question. La poussée git reste demandée à part (« Pousse »).

**Script** : [`d12-rv-porte.sh`](../d12-rv-porte.sh), commité en `69cffa94`.
- L'étape `porte` rend le gabarit du Job comme `juger`, le passe en `kubectl create --dry-run=server`, puis appelle `juger`.
- Essai hors ligne avec une doublure de `kubectl` : le rendu du dry-run est **identique** à celui de `juger` (255 lignes, `cmp`). La lecture des fenêtres a été essayée sur `d12-rv-rebuild.log` et `d12-s-porte.log`.
- `juger` lit aussi les journaux des conteneurs et l'état du Job et de son pod (`kubectl logs`, `get`), et le script relit `.status.succeeded`. Ce sont des lectures du Job lui-même, comme à S-12 ; la boîte ne les nommait pas.

**Ordre du lancement**, retenu après la relecture du conseiller :
1. Relecture de `git branch -r --contains HEAD`.
2. `vsa` seul.
3. **Arrêt** : `resultats/d12-rv-vsa-enonce.json` est comparé à RV-35, avec des valeurs recalculées depuis les fichiers (`policy`, `timeVerified`, les trois sha256, `inputAttestations`). Au moindre écart, rien n'est poussé dans Zot et la suite revient au propriétaire : une signature se refait, une poussée par `poc-replay` ne se retire pas.
4. `pousser_vsa`, puis `lire_vsa`, chacun seul.
5. `porte`, en arrière-plan.
6. `grafana`, au moins 5 min après la fin de `porte`. La garde est faite avant l'ouverture du journal.

Aucun commit entre la poussée git et `vsa`. Avant de commiter les journaux et les trois JSON : un grep d'IPv4, puis `secrets-depot.sh`.

## Envoi 6, fait le 10/12/2026

« Pousse » (question à 19:57:09Z, réponse à 19:57:20Z) : `1140c5b9` poussé (`3bac8bcf..1140c5b9`, `verif-push` à 2 = 2), `ls-remote` conforme et HEAD sur la branche distante, relus à 19:57:27Z. Puis, sous l'accord « Lancer l'envoi 6 (Reco.) », sans commit entre la poussée et `vsa` :

| Étape | Journal | Heures | Résultat |
|---|---|---|---|
| `vsa` | [`d12-rv-vsa.log`](d12-rv-vsa.log) | 19:57:30Z à 19:57:32Z, code 0 | **RV-34 à RV-36 tenues** : gardes passées ; `vsa_deb.py` sans KO ; énoncé signé par la clé du domaine, « Verified OK » dans la VM ; bundle v0.3 sans `tlog` ni horodatage ; énoncé `cd2174f3`, bundle `411cb2d8` |
| arrêt de contrôle | (hors journal, sur l'hôte) | après 19:57:32Z | énoncé archivé comparé à RV-35, valeurs recalculées depuis les fichiers : `policy` (`090533db`, `0cd7d1d6`), `timeVerified` 2026-12-10T19:18:09Z, `rebuild_deb.sh` `a5aae704`, `vsa_deb.py` `51246e9d`, `verifier_deb.py` `9f0d2fb4`, sujet `ca044da7`, `inputAttestations` `22763551`, `PASSED` et `POC_REPLAY_BIT_IDENTIQUE` : **aucun écart** |
| `pousser_vsa` | [`d12-rv-pousser_vsa.log`](d12-rv-pousser_vsa.log) | 19:57:44Z à 19:57:49Z, code 0 | **RV-37 tenue** : bundle revérifié sur l'hôte (0 `connect()`) ; manifeste `8444ec73` poussé par digest dans `builds/vsa/sample-app-deb12`, seul referrer du deb, aucune étiquette ; `builds/sample-app-deb12` inchangé (0 referrer, étiquettes égales) |
| `lire_vsa` | [`d12-rv-lire_vsa.log`](d12-rv-lire_vsa.log) | 19:57:51Z, code 0 | **RV-38 tenue** : VSA acceptée par la clé de VSA, refusée par celle de Chains ; provenance refusée par la clé de VSA, acceptée par celle de Chains (2 vérifiées) ; une seule connexion par commande, vers Zot |
| `porte` | [`d12-rv-porte-porte.log`](d12-rv-porte-porte.log) | 19:57:54Z à 19:58:03Z, code 0 | **RV-39 et RV-40 tenues** : dry-run accepté ; Job `porte-16-rv-bookworm-195754` : `ec` en succès sans violation (avertissement `trusted_task.tagged`, comme à S-12), horodatage `ok` (2/2), **VSA `ok`, 1/1 retenue (énoncé `cd2174f3`, celui de l'envoi)**, scan `ok` (1 énoncé vérifié dans `builds/scan/sample-app-deb12`), Job en succès |
| `grafana` | [`d12-rv-porte-grafana.log`](d12-rv-porte-grafana.log) | 20:03:31Z, code 0 | **RV-41 tenue** : par l'auditeur, comptes seulement ; audit de Zot, écritures de `poc-replay` sous `builds/vsa/sample-app-deb12` : 5 lignes (fenêtre de `pousser_vsa`, ± 60 s) ; Job de la porte : 22 lignes (fenêtre de `porte`, ± 60 s) |

**RV-42** tenue en partie. **Lu** : dans Zot, le manifeste `8444ec73` (relecture anonyme de `pousser_vsa`) ; dans le cluster, le Job gardé, en succès (fin de `porte`) ; sur l'hôte, `16/rv` ne contient que `anonyme/`, et `16/rv-porte` les sept fichiers de `juger` pour ce Job. **Déduit, non relu** (pas de ssh hors de l'envoi) : dans la VM, `~/d12rv/r5` réécrit (sha256 de `enonce.json` et de `vsa.bundle.json` affichés par `vsa`), rien d'autre.

**Écart de la boîte** : `juger` lit aussi les journaux des conteneurs et l'état du Job et du pod, et le script relit `.status.succeeded`. Ces lectures du Job lui-même n'étaient pas nommées dans la question (déjà écrit avant le lancement).

**Lecture** : le deb bookworm `ca044da7` a désormais une VSA signée par le domaine de rejeu, poussée dans Zot, et **la porte l'admet** : c'était, à S-12, le seul refus. Comme pour le deb trixie, la VSA ne revendique que `POC_REPLAY_BIT_IDENTIQUE`, et aucun niveau SLSA ([docs/01 §3](../../../../docs/01-exigences.md)).

**Suite** : l'envoi 7 (`arreter` : arrêt de `sc-replay` et de son réseau), prédictions à écrire à sec ; puis la poussée de `9c78d968` et des commits suivants, sur « Pousse ».

## Envoi 7 : arrêt de `sc-replay` et de son réseau (prédictions écrites à sec, commitées en `3f9e21a3` à 2026-12-10T20:08:02Z)

Préparé sur « continue », après l'envoi 6. Sans virsh, sans ssh, sans cluster. Modèle relu : l'étape `arreter` de
[`rejeu-go-releve.sh`](../../07d-deb-go126/rejeu-go-releve.sh) de la 07d (lignes 36 à 47), jouée le 30/11
([`e9-arreter.log`](../../07d-deb-go126/resultats/e9-arreter.log) : arrêtée 2 s après la demande). L'état de départ
attendu vient de [`d12-rv-demarrer.log`](d12-rv-demarrer.log) (16:14:09Z) ; il n'est pas relu, par la règle des actions sur les VM.

### Ce que fera l'envoi 7 (boîte de la question)

Un script neuf, `d12-rv-arreter.sh`, écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé. Il ne modifie
pas `d12-rv-domaine.sh` (son empreinte est citée par le journal de l'envoi 1). Journal `d12-rv-arreter.log`, refusé s'il existe.

- virsh sur l'hôte, toutes avec `-c qemu:///system` : `net-info supply-chain-replay`, `domstate sc-replay`, `dominfo sc-replay`
  (autostart), `list --name` et `domid` de chaque VM `sc-*`, avant et après ;
- **`shutdown sc-replay`** (ACPI) si elle tourne, attente de 120 s au plus, **aucun `destroy` de repli** ;
- **`net-destroy supply-chain-replay`** seulement si la VM est arrêtée et le réseau actif (`net-list --name`).

Ce que l'envoi ne fait pas : aucun ssh, rien dans la VM, ni dans Zot, ni dans le cluster, aucune signature, aucune requête Grafana
(les commandes virsh de l'hôte n'y sont pas visibles : précédent de l'agrandissement du 07/12 et de l'envoi 1). `sc-confiance`,
`sc-build` et `sc-stockage` ne sont que lues.

**Effets laissés** : le disque de `sc-replay` garde tout ce que RV y a écrit (`~/d12rv`, dont `r5` et la VSA ; le chroot
bookworm ; go1.26.10 sous `/opt`, depuis la 07d). Le réseau est détruit au sens de libvirt (arrêté), sa définition reste. Sur
l'hôte, `~/.cache/supply-chain-poc/16/rv` et `16/rv-porte` restent, et seul le journal s'ajoute dans `resultats/`. Un nouveau
démarrage (une autre cible de la 16) se ferait par `d12-rv-domaine.sh demarrer` ou son frère, sous un nouvel accord.

### Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| RV-43 | Avant : réseau `supply-chain-replay` actif, `sc-replay` `running`, autostart `disable` | haute (dernière preuve que la VM tourne : le ssh de `vsa`, 19:57:30Z à 19:57:32Z, [`d12-rv-vsa.log`](d12-rv-vsa.log) ; aucun arrêt depuis) |
| RV-44 | Identifiants avant : `sc-confiance=6 sc-build=7 sc-stockage=8 sc-replay=9` | moyenne (`sc-stockage` a été redémarrée par `virsh reboot --mode acpi` pendant l'incident ; je n'ai pas mesuré qu'un redémarrage ACPI garde l'identifiant) |
| RV-45 | `sc-replay` arrêtée en moins de 120 s, sans `destroy` | haute (2 s le 30/11 ; même VM, même Debian) |
| RV-46 | Après : réseau inactif, `sc-replay` `shut off`, autostart `disable` | haute |
| RV-47 | Les trois autres VM gardent leurs identifiants d'avant (la liste d'après = celle d'avant, sans `sc-replay`) | haute |

**Branches d'échec** :
- si RV-45 tombe : KO, code 1, réseau laissé actif, **rien forcé** ; la suite revient au propriétaire ;
- si la VM est déjà arrêtée au départ (RV-43 fausse) : pas de `shutdown`, le réseau est arrêté s'il est actif, et l'écart est
  consigné ;
- si un identifiant d'une autre VM change entre avant et après (RV-47 fausse) : rien n'est tenté, l'écart est consigné, la
  suite revient au propriétaire.

Dernier lancement de la session : `grafana` de l'envoi 6, fini à 20:03:31Z, code 0. Mesuré à 20:09:33Z par `pgrep -af` sur
l'hôte : aucun processus ne nomme `replay@`, `d12-rv-` ni `virsh`, hors la commande de mesure elle-même.

Une fois la VM arrêtée, RV-42 reste « en partie » : l'état de `~/d12rv/r5` ne sera relu qu'à un prochain démarrage. Aucun ssh de
relecture n'est ajouté, aucun choix n'en dépend.

### Envoi 7 : accord, script et banc (10/12/2026)

Accord « Lancer l'envoi 7 (Reco.) » : question à 2026-12-10T20:09:53Z, réponse à 20:10:09Z (journal de la session).
Script [`d12-rv-arreter.sh`](../d12-rv-arreter.sh) commité en `e6bef6fc` (empreinte `0b05e389`). Par rapport au modèle de la 07d :
`grep -x … > /dev/null` au lieu de `grep -qx` en bout de tube ; `domstate` relu (« shut off » exigé) avant tout `net-destroy`, car
la boucle d'attente s'arrête aussi si virsh échoue ; identifiants des autres VM comparés avant et après ; garde `ACCORD`.

Banc hors ligne à 20:11:33Z, sous `~/.cache/supply-chain-poc/16/rv-arret-banc`, avec une doublure de `virsh` qui consigne
chaque appel :

| Cas | Résultat | Appels qui changent l'état |
|---|---|---|
| arrêt normal | code 0 ; arrêtée 2 s après la demande ; réseau arrêté ; autres VM inchangées | `shutdown sc-replay`, `net-destroy supply-chain-replay` |
| VM déjà arrêtée, réseau inactif | code 0 ; deux lignes « ÉCART » ; autres VM inchangées | aucun |
| VM qui ne s'arrête pas (attente ramenée à 4 s dans la copie) | code 1 ; « KO … rien forcé » ; réseau laissé actif | `shutdown sc-replay` seul, aucun `destroy` |
| sans `ACCORD` | refus, code 1 | aucun |
| journal existant | refus, code 1 | aucun |

Après la relecture du conseiller (après `d644731c`) : `shutdown` reçoit `--mode acpi` (sans lui, libvirt choisit la méthode ;
`man virsh` relu), et la doublure refuse un `shutdown` sans ce drapeau. Banc rejoué (passage 2, 20:13:56Z, dossiers `p2-*`),
empreinte du script `715aa80b` :

| Cas | Résultat | Appels qui changent l'état |
|---|---|---|
| arrêt normal | code 0 ; arrêtée 2 s après la demande ; réseau arrêté ; autres VM inchangées | `shutdown sc-replay --mode acpi`, `net-destroy` |
| VM déjà arrêtée, réseau inactif | code 0 ; deux « ÉCART » | aucun |
| VM qui ne s'arrête pas (4 s) | code 1 ; « KO … rien forcé » ; réseau actif | `shutdown` seul |
| panne de virsh après le `shutdown` | code 1 ; `domstate` relu « running » : « KO … rien forcé » ; réseau actif | `shutdown` seul, **aucun `net-destroy`** |
| identifiant d'une autre VM changé | code 1 ; « ÉCART autres VM … rien tenté » | `shutdown`, `net-destroy` (faits avant la comparaison) |

Lancement en arrière-plan (attente de 120 s au plus, plus les appels virsh : au-delà du délai d'une commande au premier plan).

## Envoi 7, fait le 10/12/2026

Lancé en arrière-plan sur « Lancer l'envoi 7 (Reco.) ». Journal [`d12-rv-arreter.log`](d12-rv-arreter.log) : de 20:14:20Z à
20:14:24Z, code 0, HEAD `0c8b6669`, script `715aa80b`.

| N° | Mesuré | Verdict |
|---|---|---|
| RV-43 | avant : réseau `yes`, `sc-replay` `running`, autostart `disable` | tenue |
| RV-44 | avant : `sc-confiance=6 sc-build=7 sc-stockage=8 sc-replay=9` | tenue (le redémarrage ACPI de `sc-stockage` a gardé son identifiant) |
| RV-45 | arrêtée 4 s après la demande, `shutdown --mode acpi`, aucun `destroy` | tenue |
| RV-46 | après : réseau `no`, `sc-replay` `shut off`, autostart `disable` | tenue |
| RV-47 | après : `sc-confiance=6 sc-build=7 sc-stockage=8`, égal à l'avant | tenue |

**RV-43 à RV-47 tenues, 0 écart.** Les mêmes identifiants qu'au démarrage de l'envoi 1 (16:14:09Z). Le journal ne contient ni
adresse IPv4, ni chemin personnel, ni adresse électronique (grep avant commit).

**Laissé** : le disque de `sc-replay` (`~/d12rv`, le chroot bookworm, go1.26.10 sous `/opt`) ; la définition du réseau ; sur
l'hôte, `~/.cache/supply-chain-poc/16/rv` et `16/rv-porte`. Le dossier du banc `16/rv-arret-banc` (doublure et copies du script,
lus par aucun script) est effacé après ce commit, par `find -delete`. RV-42 reste « en partie ».

**Suite** : la poussée de `9c78d968` et des commits suivants, sur « Pousse » ; puis la cible suivante de la 16.

## Limites

- L'indépendance reste celle de la 10 : un domaine **technique**, administré par le propriétaire (écart D1 b documenté). Le chroot vient du même instantané, et Go amont de la même archive vérifiée.
- Que les journaux de la VM elle-même remontent dans Grafana n'est pas relu. La poussée de la VSA, elle, y est visible : mesuré à l'envoi 6 (RV-41, 5 lignes de l'audit de Zot).
- Temps de RV : non estimé.
- La réserve « scan planifié » reste hors de RV.

## Relectures

Le conseiller a relu ce dessin après `62ff97d0`. Retouches faites ensuite, **non relues** :
- chemins propres à RV dans la VM et sur l'hôte, rien de la 07d écrasé ;
- crochets corrigés (trois de la plateforme, plus la lecture du cache) ;
- risque de mmdebstrap appuyé sur `d12-t-banc.log` ; apt de la VM ajouté au relevé ;
- envoi 1 détaillé à partir de `rejeu-go-releve.sh`, relu ; redirection relue dans `d12-releve-reseau.log` ;
- `e9-releve.log` relu ; grep de `rejeu.sh` pour RV-1 ;
- voie A par précédent, et poussée obligatoire de l'envoi 5, écrites.

Prédictions de l'envoi 4 : le conseiller les a relues après `cca2c465`. Retouches faites ensuite, **non relues** : effets sur l'hôte nommés dans RV-33 (`16/rv/anonyme`), RV-29 reformulée, branche « ssh non revenu », ordre libre avec la correction de la politique.

Consignation de l'envoi 4 et politique corrigée : le conseiller les a relues après `412dae32`. Retouches faites ensuite, **non relues** : RV-33 séparée entre le lu et le déduit, constat sur le commentaire d'`etape_vsa`, politique figée (en-tête retiré, « Versions »), et section 4 bis réécrite en déduction.

Prédictions de l'envoi 6 : le conseiller les a relues après `d0947838`. Retouches faites ensuite, **non relues** : gardes de RV-34 mesurées à sec, ordre sans commit entre la poussée et `vsa`, fenêtre de Grafana tirée des journaux, grep d'IPv4 avant commit, RV-40 relevée à « haute » après lecture de `scan.rego`.

`d12-rv-porte.sh` : le conseiller l'a relu après `69cffa94`. Retouches faites ensuite, **non relues** : `|| true` sur la lecture de la ligne VERDICT, garde des 5 min de `grafana` avant l'ouverture du journal (et contre un journal de porte absent), ordre du lancement et lectures du Job écrits ci-dessus.

Consignation de l'envoi 6 : le conseiller l'a relue après `9c78d968`. Retouches faites ensuite, **non relues** : « Suite », Limites (Grafana mesuré), mention du refus levé dans le README.

Prédictions de l'envoi 7 : le conseiller les a relues après `3f9e21a3`. Retouches faites ensuite, **non relues** : heure du titre rattachée au commit, preuve de RV-43 tirée de `d12-rv-vsa.log`, branche de RV-47 sans lecture de cause, absence de tâche mesurée par `pgrep`, RV-42 laissée « en partie ».

`d12-rv-arreter.sh` et son banc : le conseiller les a relus après `d644731c`. Retouches faites ensuite, **non relues** : `--mode acpi`, cas « panne » et « identifiant changé » du banc, lancement en arrière-plan.

Consignation de l'envoi 7 (section « Envoi 7, fait », README, docs/03 l.41) : le conseiller l'a relue après `3287e66d`. Aucune retouche ensuite, hors cette ligne.
