# Brique 16, Ubuntu 24.04 : dessin à sec des variantes de tâches noble

Écrit le 10/12/2026, à partir de 21:33:36Z (`date -u`), après le « continue » du propriétaire de 21:29:33Z (journal de la session). Ce « continue » ne vaut que la préparation à sec.

**Lecture locale seulement** : le dépôt, les résultats archivés et les index de noble gardés dans le cache. Aucune requête externe, aucun ssh, aucun `kubectl`. Le conseiller a relu l'orientation avant l'écriture.

Modèle : [`d12-dessin.md`](d12-dessin.md). Sources : [cadrage](u24-cadrage.md) (amorce « Garder ubuntu:24.04 (A) ») et [relevé](u24-releve-predictions.md).

## Lectures faites pour ce dessin

- **Préfixes des `Filename:`** dans les six index de `noble`, `noble-updates` et `noble-security` : uniquement `pool/main` et `pool/universe`, sans `pool/updates`. Les trois poches partagent un seul arbre (`snapshot.ubuntu.com/ubuntu/<T>`).
- **dpkg-dev** : 1.22.6ubuntu6 (`noble`), puis 1.22.6ubuntu6.6 (`-updates` et `-security`). C'est en dessous de 1.22.12, le seuil de l'étape fakeroot de sbuild (bookworm, [`d12-dessin.md`](d12-dessin.md), additif d'après L2). Le critère du verrou devrait donc être celui de bookworm : verrou = `Installed-Build-Depends` ∪ F. C'est une lecture, pas une mesure.
- **mmdebstrap 1.4.3-6 est dans `noble/universe`**, et n'a de version dans aucune autre poche. `universe` est donc requis par l'amorce et la racine, quel que soit le sort de nodejs.
- **Précédent des réponses de Debian 12** ([`d12-dessin.md`](d12-dessin.md), lignes 168 et 169) : seule la réponse « Nouveaux dépôts » (B2) est déclarée valoir pour les trois autres cibles. La réponse « Hors ligne » (A1) ne l'est pas.
- **Amorce de la 06** : copiée par digest dans Zot, sous `amont/library/debian` (étape `amorce` de [`s1.sh`](../../06-deb-sbuild/s1.sh), lignes 9 et 135 à 140). La recherche des clés de `zot.json` qui contiennent « amont » n'a rien trouvé : les droits sur ce chemin ne sont **pas relus**.
- **Sortie réseau de `prefetch-deb`** ([`prefetch-deb-sortie.yaml`](../../08c-durcissement/politiques/cilium-sortie/prefetch-deb-sortie.yaml), lignes 1 à 9) : adresses publiques **en 80 seulement**, en HTTP. Si `snapshot.ubuntu.com` sert les mêmes chemins en HTTP, la politique n'a pas à changer. Ce n'est **pas lu** : le relevé est passé en HTTPS.

## Ce qui n'est pas une question

### Les noms des tâches sont gardés

Comme pour bookworm, `porte.rego` s'accroche aux noms `prefetch-deb`, `construire-deb` et `preparer-deb`, et la porte reste hors de cette brique. Les variantes noble gardent donc ces noms. Leurs bundles prennent l'étiquette **`16-u24`** ; les étiquettes `16` et `16-d12` ne sont jamais déplacées. La limite reste celle de bookworm : la porte ne distingue pas la suite.

### Noms des produits (précédent B2)

- `builds/sample-app-ubuntu2404` pour le deb, sa fermeture, ses signes et ses scans ;
- `builds/builders/sbuild-ubuntu2404` pour le constructeur.

Ces noms sont proposés ici et seront confirmés dans les prédictions de T.

### Le constructeur sous A : racine noble et chroot noble

Ce modèle reprend celui de la 06 (D4 a). L'amorce `ubuntu:24.04@168a88cc…` installe hors ligne mmdebstrap 1.4.3 et ses dépendances, puis bâtit **la racine et le chroot**, tous deux en noble. Conséquences lues, non mesurées :

- **Pas de témoin gratuit.** La couche racine ne sera pas `999a0ae4` (la racine trixie) : c'est une racine neuve. Zot ne déduplique rien, et le coût du constructeur porte sur ses deux couches. On peut l'estimer à quelques centaines de Mo, puis de l'ordre de 0,7 Go ; c'est une **extrapolation** faite d'après bookworm. La marge sous l'alerte de `sc-stockage` n'a pas été relue depuis le 07/12.
- **Le sbuild de la racine sera celui de noble** : 0.85.7, ou 0.85.10 si `-updates` est retenue. La chaîne en service et la VM de rejeu ont 0.89.3.
  - La commande de `construire-deb` (`--chroot-mode=unshare`, chroot en tar, `--no-apt-update`) n'est éprouvée qu'avec 0.89.3. Avec 0.85.x, elle n'est **pas lue**.
- **Liste d'amorce** : elle contient ce que mmdebstrap 1.4.3 exige au-delà du contenu de l'image. Elle dépend donc de l'image tirée (jalon I).

### Un seul arbre, deux composants

La variante de `prefetch-deb` lit `main` et `universe` des poches retenues, dans un seul arbre `miroir/`. Elle admet `pool/main/*.deb` et `pool/universe/*.deb`, rien d'autre. `construire-deb` admet déjà tout chemin `pool/*.deb` : son diff devrait se limiter à l'image et à la suite. C'est la lecture du correctif de bookworm, à recompter à T.

### Go amont, version du paquet

- **Go amont** 1.26.11 est ajouté au chroot comme pour bookworm (relevé, critère ligne 2).
- **Version proposée** : `1.0.0-4~ubuntu24.04u1`, suite `noble`, dans un `debian/changelog` propre. Le propriétaire peut la refuser.

## Égalité au rejeu : trois voies, un banc pour départager

Deux égalités sont en jeu, et non une seule :
- la **couche du chroot**, que la politique de replay de Debian 12 exige (ligne 48) et qu'une politique noble reprendrait par précédent ;
- le **deb reconstruit**.

Pour Debian 12, la plateforme et la VM avaient le même mmdebstrap amont (1.5.7) et le même sbuild (0.89.3). Sous A, pour noble, la plateforme aurait mmdebstrap 1.4.3 et sbuild 0.85.x, et la VM les versions 1.5.7 et 0.89.3.

Voici les trois voies du rejeu, de la moins chère à la plus chère :

1. **Les outils de la VM tels quels**, comme pour Debian 12 : mmdebstrap 1.5.7 et sbuild 0.89.3 rebâtissent le chroot et le deb. C'est le moins cher, si les deux égalités tiennent malgré les deux écarts de version.
2. **Une racine noble rebâtie dans la VM**, puis mmdebstrap 1.4.3 et sbuild 0.85.x lancés depuis cette racine. Mais cette voie ramène dans la VM « mmdebstrap 1.5.7 de trixie vers noble » pour bâtir la racine d'outils, avec le trousseau d'Ubuntu et sudo. C'est exactement ce qui n'est pas mesuré pour la graine.
3. **Une politique qui lie par la liste des paquets** (noms, versions, sha256 des `.deb`), et non par les bits de la couche. C'est un changement de politique, que le propriétaire devra valider.

**Ce qui départage : un banc hors ligne avant la signature de T** (jalon BE ci-dessous). Il construit, avec les mêmes `.deb` :
- le chroot noble par le mmdebstrap 1.4.3 de l'image, puis par le mmdebstrap 1.5.7 de la graine, et compare les deux couches ;
- le deb, par sbuild 0.85.x puis par sbuild 0.89.3, et compare les deux manifestes.

Les `.deb` viendront comme au banc de T pour bookworm. Ce dessin ne lit pas d'où celui-ci les a pris (`d12-t.sh` emploie des pods d'essai `prefetch`), et ce point est à lire avant les prédictions de BE. **La question des voies ne sera posée qu'après ce banc, et seulement si la voie 1 échoue.**

## Jalons proposés (aucun lancé)

| Jalon | Contenu | Accord |
|---|---|---|
| SA | Santé de noble (durée de support) et de son nodejs : 18.19.1, `universe`, **aucune mise à jour dans les trois autres poches** (mesuré). Verdict au doc 04 **avant T**. La sortie que le doc 04 nomme déjà pour nodejs 18 (Node amont, ligne 227) peut changer le chroot | relevé nommé, puis question de verdict |
| I | Tirage de `ubuntu:24.04@168a88cc…` : copie par digest dans Zot (`amont/library/ubuntu`, sur le modèle de la 06) et dans le cache. L'hôte des blobs de docker.io n'a **pas été mesuré** (J1 n'a tiré aucune couche). Deux contrôles après le tirage : les versions installées de l'image sont au plus celles de l'index à T, et les outils qu'emploie le script de la tâche sont présents | téléchargement et écriture dans Zot, nommés |
| L1 | Listes de l'amorce, de la racine et du chroot, par simulation hors ligne dans la racine de l'image, sur les index du cache. La forme (hors ligne, comme A1) est proposée avec les prédictions de L1 | nommé |
| BE | Banc d'égalité, hors ligne, décrit ci-dessus | nommé |
| T | Variantes de `prefetch-deb` et de `construire-builder`, pod d'essai, puis signature ; pipeline du constructeur | nommé |
| B | Build du constructeur `sbuild-ubuntu2404` | nommé |
| L2 | Verrou, critère `Installed-Build-Depends` ∪ F (dpkg-dev < 1.22.12) | nommé |
| P, D | Fermeture, puis variante de `construire-deb` et build du deb sous Kata | nommés |
| Q | Ajout des bundles `16-u24` à `taches.yml`, puis pose | accord de politique |
| S | Signature OpenPGP, signes (secret « lien » neuf), scan, Grafana | nommés |
| RV | Rejeu dans `sc-replay` par la voie retenue après BE, politique noble à figer, VSA | nommés |

L'additif à l'ADR 0002 (sources d'Ubuntu) s'écrit avant Q, comme pour bookworm.

## Question au propriétaire : quelles poches pour la racine et le chroot ?

Le précédent de bookworm est `bookworm` + `bookworm-security` (« Ajouter -security (Reco.) », 07/12). Ce que montrent les index du cache :

- apt (2.8.4ubuntu0.1) et dpkg (1.22.6ubuntu6.6) ont **les mêmes versions** dans `-updates` et dans `-security` ;
- sbuild 0.85.10, uidmap et iproute2 ne sont mis à jour **que dans `-updates`** ;
- nodejs n'a aucune mise à jour, ni dans l'une ni dans l'autre ;
- `-backports` n'apporte que sbuild 0.88.3, inutile au build.

| Option (libellé) | Contenu | Prix lu |
|---|---|---|
| **« noble + security (Reco.) »** | Précédent de bookworm : `noble` et `noble-security`, `main` et `universe` | Corrections de sécurité prises ; sbuild 0.85.7 dans la racine ; les correctifs hors sécurité de `-updates` ne sont pas pris |
| « noble + updates + security » | Les trois poches | Arbre plus gros (deux index de plus par composant) ; sbuild 0.85.10 ; écart au précédent de bookworm, qui n'avait pas `-updates` |

La réponse ne vaut que la préparation à sec : elle fixe les poches que liront L1 et T.

## Limites

- Aucune mesure : toutes les conséquences ci-dessus sont lues.
- Le lien entre l'étiquette de l'image et la branche `ubuntu-base` n'est toujours pas établi (verdict de l'image, J3).
- `/home` a 28,2 Go libres le 10/12 (78,2 Go le 07/12). Rien de plus n'est mesuré.

## Relectures

- Le conseiller a relu l'orientation avant l'écriture.
- La relecture du texte se fait après le commit.
