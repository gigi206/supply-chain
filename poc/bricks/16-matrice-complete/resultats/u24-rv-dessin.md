# Ubuntu 24.04, RV : rejeu du deb noble dans `sc-replay` et VSA (dessin à sec, 28/12/2026)

Dernier jalon technique de la cible Ubuntu 24.04. Après [S](u24-s-predictions.md), la porte ne refuse plus `9a39e898…` que faute de VSA. RV rebâtit le paquet dans une VM à part, réseau coupé, puis signe et publie cette VSA. Modèle : [RV de Debian 12](d12-rv-dessin.md).

Ce dessin n'a rien lancé : ni VM, ni ssh, ni Zot, ni cluster, ni requête externe.

## Deux sessions, à cause de la règle des 24 heures

La [politique du rejeu](../rejeu-d12/politique-replay-deb12.md) (section 3, « Délai ») demande au moins 24 h entre la fin du build et la reconstruction comptée. `d-16-u24-deb-1` a fini le 28/12 vers 20:26:40Z ([journal de D](u24-d2-build.log), lignes 73 et 122) ; l'heure exacte est dans la provenance, que la VM lira. La reconstruction comptée ne peut donc pas partir **avant le 29/12 vers 20:27Z**. `rejeu-u24.sh rebuild` et `vsa_deb.py` refusent plus tôt.

Raccourcir ce délai serait un assouplissement de la politique : ce n'est pas proposé.

| Session | Quand | Étapes | VM |
|---|---|---|---|
| **A** | dès l'accord | `demarrer-a`, `releve`, `chroot`, `racine`, `transporter`, `verifier`, `repetition`, `vsa_essai`, `arreter-a` | `sc-replay` et `sc-stockage` seules |
| **B** | à partir du 29/12, 20:27Z | `demarrer-b`, `rebuild` (lien coupé, 20 min) ; poussée git ; `vsa`, `pousser_vsa`, `lire_vsa`, porte, Grafana ; arrêt | `sc-replay`, puis les trois VM du cluster |

La session A porte tout le risque technique : un chroot différent se verrait dès maintenant. Tout faire en une fois après l'échéance éviterait un allumage, au prix de découvrir un écart un jour plus tard. B sera dessinée et demandée à part, avec la politique du rejeu à valider et une poussée git, sans laquelle `vsa` refuse.

**Fraîcheur du scan en B** : la porte admet un scan de 7 jours au plus ([`policy-scan.yaml`](../../07a-sbom-grype/politique/porte/policy-scan.yaml)). Celui du 28/12 à 21:51Z vaut jusqu'au 04/01 : pas de nouveau scan nécessaire.

**Session A sans cluster** : Zot et Forgejo sont des services systemd de `sc-stockage`, et le serveur RKE2 est sur `sc-confiance`, qui reste éteinte. OpenBao n'est pas requis. L'agent RKE2 y cherchera en vain son serveur. Une autre session vient d'allumer cette VM seule, moins d'une minute, pour lire Zot, et l'a éteinte à 22:13:58Z (son message, non relu ici) ; jamais pendant toute une session de travail.

## Ce qui change par rapport à Debian 12

| Élément | Debian 12 | Ubuntu 24.04 | Source |
|---|---|---|---|
| Deb jugé | `ca044da7…` | `builds/sample-app-ubuntu2404@9a39e898…` | [D](u24-d2-build.log), ligne 126 |
| PipelineRun | `aab5cf5e…` | `3e7a61ab…` | même journal, ligne 72 |
| Image de build | `sbuild-debian12@5b257f00` | `sbuild-ubuntu2404@c04cb4ae…` | même journal |
| Fermeture deb | `2ba7f426`, 167 paquets | `b150110f…`, 152 paquets | même journal, ligne 110 |
| Chroot sans Go | `233a2b4f`, 141 paquets | `835c2f4a…`, 386 048 000 octets, 132 paquets | [B](u24-r13-b-build.log), ligne 214 |
| Avec Go amont | `a63a4833` | `978a326a…` | ligne 215 |
| Avec Go puis Node amont | — | `3ec94193…`, 784 138 240 octets | ligne 217 |
| Couche du chroot | `1690067a` | `5fb368fa…` | ligne 220 |
| Instantané | deux, `snapshot.debian.org`, http | un seul, `snapshot.ubuntu.com` du 10/12, **https**, `main universe`, deux suites | pipeline signée |
| `SOURCE_DATE_EPOCH` | `sde` | **`sde-chroot`** (1796860800) | pipeline signée |
| mmdebstrap | — | en plus : `--skip=output/dev`, `--keyring` | tâche signée `construire-builder` |

Les quinze lignes clés de la recette, cherchées à sec dans les tâches signées `construire-deb` noble et `preparer-deb`, y sont toutes.

**Trousseau d'Ubuntu, point neuf.** La VM est une Debian 13 et ne connaît a priori pas la clé d'Ubuntu. L'hôte y copie le paquet `ubuntu-keyring`, dont [la liste versionnée](../ubuntu2404/chroot-noble.txt) (ligne 129) fixe le sha256 : la même ancre que la plateforme. L'indépendance est donc un peu moindre que pour Debian, où la VM a son propre trousseau. La politique du rejeu le dira.

**Node, second point neuf.** L'archive est transportée avec ses sommes signées ; la VM vérifie la signature (empreinte `5BE8A3F6…`, inscrite dans le script), puis l'archive et `bin/node`.

## Scripts

| Fichier | Rôle |
|---|---|
| [`u24-rv-domaine.sh`](../u24-rv-domaine.sh), [`u24-rv-releve-vm.sh`](../u24-rv-releve-vm.sh) | allumage, relevé, arrêt |
| [`u24-rv-racine.sh`](../u24-rv-racine.sh), [`u24-rv-chroot-vm.sh`](../u24-rv-chroot-vm.sh), [`u24-rv-racine-vm.sh`](../u24-rv-racine-vm.sh) | chroot, puis Go et Node |
| [`rejeu-u24.sh`](../rejeu-u24.sh), [`rejeu-u24/`](../rejeu-u24/) | copies **générées** par [`u24-rv-copie.py`](../u24-rv-copie.py) depuis Debian 12 ; [remplacements et diff](u24-rv-copie.diff) |
| [`u24-rv-banc.sh`](../u24-rv-banc.sh) | banc local |

## Mesuré à sec

- **`sqv` 1.3.0 de Debian 13**, la version relevée dans la VM le 10/12, accepte les sommes signées de Node et les deux `InRelease` d'Ubuntu. Il refuse un `InRelease` altéré, et le trousseau Debian refuse Ubuntu (« Missing key ») : c'est le témoin négatif de la session. Essai à la main, non journalisé ; le banc rejoue la partie Node.
- **[Banc](u24-rv-banc.log) tenu au passage 3** : 5 cas, 7 contrôles. À partir du chroot de BE1b (`835c2f4a…`), le script redonne `978a326a…`, `3ec94193…` et la couche `5fb368fa…`. Refusés comme prévu : signature de Node altérée, `.deb` hors liste, chroot différent.
- **Défaut trouvé par le banc** ([passage 2](u24-rv-banc-passage2.log)) : l'archive de Node porte l'uid 1001, que `tar` ne peut pas restituer sous `unshare -r`. Corrigé par `--no-same-owner`. Le [passage 1](u24-rv-banc-passage1.log) avait échoué sur deux défauts du banc lui-même.
- **Non couvert par le banc** : `mmdebstrap` y est une doublure. Son résultat depuis le réseau, avec l'apt 3.0.4 de la VM, n'est mesuré qu'en session A.
- Prérequis de l'hôte présents (`test -s`) : clé ssh du domaine, archives, signatures, clés publiques, CA, mot de passe de `poc-replay`.

## Ce que fera la session A (boîte de la question)

- **Hôte** : allume `sc-stockage` et `sc-replay` avec leurs deux réseaux, puis arrête par ACPI ces deux VM, sans rien forcer. Lectures anonymes de Zot (deb, provenances, entrées) et de Forgejo (clone de `sample-app`).
- **Dans `sc-replay`** : ssh en compte `replay`. `sudo` pour `mmdebstrap`, pour vider l'arbre de travail et pour lancer la répétition (`systemd-run`).
- **Réseau externe** : `snapshot.ubuntu.com` seul, depuis la VM, en https : deux lectures au relevé, puis apt (index et paquets, requêtes non comptées).
- **Écrit** : `/home/replay/u24rv` et `/var/tmp/u24rv-r4` dans la VM ; journaux dans `resultats/` ; dossiers temporaires de l'hôte effacés.
- **`vsa_essai`** : construit l'énoncé de la VSA dans la VM pour essayer le code avant le jour de la signature, et doit le refuser.
- **Ne fait pas** : aucune signature, aucune écriture dans Zot ou Forgejo, rien dans le cluster. `~/s6b` et `~/d12rv` ne sont pas touchés.
- **Grafana** : rien à relever pendant A, le cluster étant éteint. Les lectures de Zot restent dans son journal d'audit sur `sc-stockage`. Leur collecte à l'allumage suivant est attendue, non mesurée.

## Prédictions de la session A

| N° | Prédiction | Confiance |
|---|---|---|
| UR-1 | Les quatre VM éteintes au départ ; seuils tenus ; ssh, Zot et Forgejo répondent en moins de 240 s | moyenne : `sc-stockage` allumée seule une fois, par une autre session |
| UR-2 | Relevé : mmdebstrap 1.5.7, Go 1.26.10, `xz` et la clé de VSA présents ; aucun chemin de RV | haute (relevé du 10/12, VM non rallumée par cette session depuis) |
| UR-3 | Au moins 6 000 Mo libres dans la VM | moyenne (10 131 Mo le 10/12, avant les rejeux de Debian 12) |
| UR-4 | `InRelease` de noble et de noble-security égaux à `cdb2f31d…` et `b5e9600a…`, sans redirection ; refusés par le trousseau Debian | haute, sauf « sans redirection » (moyenne) |
| UR-5 | mmdebstrap en code 0 ; aucun `.deb` hors liste ; 132 paquets égaux à la liste ; `./dev` vide | haute |
| UR-6 | **Chroot sans Go égal à `835c2f4a…`**, 386 048 000 octets | moyenne-haute : même valeur obtenue par mmdebstrap 1.4.3 et 1.5.7 (BE1b) ; le passage de `file://` à https était sans effet pour Debian |
| UR-7 | Témoin négatif refusé sur la clé | haute |
| UR-8 | `978a326a…`, `3ec94193…`, couche `5fb368fa…` | haute si UR-6 tient (banc) |
| UR-9 | `transporter` : 7 entrées, 2 bundles horodatés, manifeste seul de l'image de build | haute |
| UR-10 | `verifier` : 0 KO ; provenance `3e7a61ab…` ; couche du domaine égale à celle de l'image déclarée | haute si UR-8 tient |
| UR-11 | `repetition` : verrou de 152 paquets, 0 ligne apt en http(s), deb `89aa7ad0…` (2 048 852 octets), **manifeste reconstruit `9a39e898…`**, `PASSED` | moyenne-haute : premier build de noble hors de Kata |
| UR-11b | `vsa_essai` : refus sur **exactement 3 KO** (lien établi au départ, à la fin, et délai de 24 h) ; énoncé construit, **non écrit, rien signé** ; politique en brouillon | haute |
| UR-12 | Durée de `sbuild` dans la répétition inférieure à 900 s, donc compatible avec les 1 200 s de coupure de B | moyenne : 384 s sur la plateforme |
| UR-13 | Les deux VM éteintes sans forcer, réseaux arrêtés | haute |

**Branches d'échec**
- UR-1, UR-2 ou UR-3 : arrêt avant toute écriture dans la VM, puis `arreter-a`.
- UR-6 : `racine` refuse. Le chroot et ses listes restent dans la VM pour un diagnostic ; la suite revient au propriétaire.
- UR-11 : l'arbre de travail est gardé ; décision du propriétaire.
- Une étape en échec n'est pas rejouée sans nouvelle question ; `arreter-a` est joué dans tous les cas.

## Relecture

Le conseiller a relu ce dessin et les scripts après `e8aa8975`. Retouches faites ensuite, **non relues** :
- `vsa_essai` ramené en session A avec 3 KO attendus : en B, il aurait jugé la fin de la répétition du 28/12 et refusé pour le délai ;
- sonde de Zot : lecture anonyme du manifeste du deb, au lieu de `/v2/`, jamais mesurée en anonyme ;
- [politique du rejeu](../rejeu-u24/politique-replay-u24.md) écrite en brouillon, à valider avant B.

Les deux pilotes, lancés avec une étape inconnue, lisent toutes leurs valeurs et sortent en code 2.

## Limites

- L'indépendance est technique : même propriétaire, même hôte, même instantané, mêmes archives amont.
- La provenance des fermetures et de l'artefact de packaging n'est pas vérifiée par le domaine, seulement leurs digests.
