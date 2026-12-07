# Brique 16 : cadrage à sec d'une première cible, Debian 12

Écrit le 07/12/2026 sur le « continue » du propriétaire (2026-12-07T08:08:23Z), qui ne vaut que la préparation à sec. **Lecture locale seulement** : dépôt, résultats archivés de J1, J2, G1 et du chantier d'auto-amorçage. Aucune requête externe, aucun ssh, aucun `kubectl`, aucune lecture du vrai Zot. Direction relue par le conseiller avant l'écriture.

Le modèle est le cadrage de la cascade ([`c-cadrage.md`](../auto-amorcage/c-cadrage.md)). Ce cadrage ne tranche rien : la cible, l'amorce et la chaîne Go font chacune l'objet d'une question.

## Pourquoi une première cible

- Le point 1 ([relu le 07/12](p1-marge-0712.md)) ne bloque pas une cible seule : environ 0,97 Go pour une cible deb, face à 5,89 Go de marge sous l'alerte. Il bloque les quatre ensemble.
- Le build réel d'une cible donne le **coût mesuré par cible**, que la lecture ne peut pas donner. C'est ce chiffre qui dimensionnera le disque, si le propriétaire choisit de l'agrandir.

## Choix de la cible : le critère qui tranche

Le critère est le suivant : **la cible se prépare-t-elle sans nouvelle image externe à télécharger ni à épingler ?** Lu dans le README de la 16 (ligne 116) :

| Cible | Amorce retenue | Image externe à tirer ? |
|---|---|---|
| Debian 12 | `sbuild-debian13`, l'image du constructeur (« sbuild-debian13 (Reco.) », 2026-12-04T23:33:16Z) | **Non** : la graine `627a3614` est déjà dans Zot et dans le cache de l'hôte (G1) |
| Ubuntu 24.04 | image Ubuntu, « À surveiller », chemin critique | **Oui** : « digest non épinglé » |
| AlmaLinux 9 | `docker.io/library/almalinux`, « À surveiller », chemin critique | **Oui** : « digest non épinglé » |
| CentOS Stream 10 | image reliée au compose du 30/11, « À surveiller » | **Oui** : « digest non épinglé » |

**Debian 12 est la seule cible qui remplit le critère.** Elle reprend aussi le plus de la chaîne en service : sbuild, mmdebstrap, `snapshot.debian.org` et la 07d.

## Trois inconnues, écrites en face

1. **mmdebstrap de trixie vers bookworm n'est pas mesuré.** C'est mmdebstrap 1.5.7, celui de la racine de l'image, qui installe une racine bookworm ([`verdict-j3.md`](verdict-j3.md), ligne 57).
2. **Le troisième signataire de l'`InRelease` de bookworm n'a pas d'ancre dans le dépôt.** C'est `F8D2585B8783D481`, la clé « release 12 » ([`j2-predictions.md`](j2-predictions.md), ligne 33).
   - J2 l'a lue par deux canaux, ftp-master et salsa, avec la même empreinte (Q4 tenue, ligne 162).
   - Les deux autres signataires sont ancrés par le banc OBS (Q3).
   - Le trousseau que le build de bookworm acceptera reste à écrire (point 7).
3. **L'amorce décidée n'existe plus sous le nom décidé.**
   - La décision du 04/12 nomme « l'image du constructeur de la 06 » (`749d746c`). Ce digest n'est plus servi par Zot (404 relevé en G1).
   - La graine `627a3614` est le constructeur de la 07d, Go amont compris.
   - Sa couche racine, qui porte mmdebstrap, est `999a0ae4…` : elle est **égale à celle de la 06** ([`g1-predictions.md`](../auto-amorcage/g1-predictions.md), ligne 22).
   - C'est une décision à reposer, pas à supposer (question 3).

## Point 4 : quelle chaîne Go

- `poc/sample-app/go.mod` exige `go 1.24`.
- Dans la 07d, le paquet ne déclare aucune dépendance de construction sur Go (`Build-Depends: debhelper-compat (= 13), nodejs`). Go amont 1.26.11 est posé dans le chroot, sous `/usr/local/go` (`pipeline-go.sh`, ligne 379).
- **Go de bookworm : aucun index de bookworm n'a été lu par le PoC.** La version de `golang-go` dans bookworm, et dans ses rétroportages, n'est donc pas établie ici. Si elle est inférieure à 1.24, « Go de la distribution » n'est pas une option réelle. **À lire dans l'index avant toute question** : c'est une requête externe, à faire avec les relevés de la première étape.
- L'archive de Go amont de la 07d est un binaire statique, sans dépendance à la distribution. Son emploi dans un chroot bookworm n'est pas mesuré.

## Inventaire de ce qui fige `trixie` dans la chaîne deb en service

Relevé par `git grep -E "trixie|debian13|debian-13|bookworm"` sur `07d-deb-go126` et sur les dossiers `taches/` et `pipelines/` du chantier, hors journaux et hors `resultats/`. La 07d est la chaîne en service ; la 06 n'est pas relevée.

| Fichier | Rôle | Ce qui est figé |
|---|---|---|
| [`auto-amorcage/taches/prefetch-deb.signee.yaml`](../auto-amorcage/taches/prefetch-deb.signee.yaml) | tâche signée en service | `dists/trixie/…` (lignes 69 à 88), y compris l'URI de l'entrée résolue de la provenance |
| [`auto-amorcage/taches/construire-builder.signee.yaml`](../auto-amorcage/taches/construire-builder.signee.yaml) | tâche signée en service | contrôle de l'`InRelease` de trixie (lignes 77 à 81), sources `trixie main` (112, 113), suite passée à mmdebstrap (124), chemin `opt/sbuild/trixie-amd64.tar` (147, 148) |
| [`auto-amorcage/pipelines/builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml) | pipeline signée en service | dépôt de publication `builds/builders/sbuild-debian13` (ligne 502) |
| [`07d/deb/construire-deb.signee.yaml`](../../07d-deb-go126/deb/construire-deb.signee.yaml) | tâche signée en service | image `sbuild-debian13@627a3614` (ligne 12) ; `sbuild --chroot=/opt/sbuild/trixie-amd64.tar --dist=trixie` (ligne 68) |
| [`07d/packaging/debian/changelog`](../../07d-deb-go126/packaging/debian/changelog) | source du paquet | suite `trixie` sur les quatre entrées |
| [`07d/packaging/verrou-deb.txt`](../../07d-deb-go126/packaging/verrou-deb.txt) | verrou de la fermeture | 158 paquets aux versions de trixie (par exemple `base-files 13.8+deb13u7`) ; non relevé par le motif, lu à part |
| [`07d/rejeu/rebuild_deb.sh`](../../07d-deb-go126/rejeu/rebuild_deb.sh), [`verifier_deb.py`](../../07d-deb-go126/rejeu/verifier_deb.py) | rejeu indépendant (10) | chroot `trixie-amd64*.tar`, `--dist=trixie`, dépôt `sbuild-debian13` |
| [`07d/pipeline-go.sh`](../../07d-deb-go126/pipeline-go.sh) | script de mesure de la 07d | dépôt `sbuild-debian13` (ligne 52), contrôles E4 et E11 sur trixie (349, 377 à 380) |
| [`07d/index-instantane.sh`](../../07d-deb-go126/index-instantane.sh) | relevé d'instantané | `trixie` et `trixie-backports` (lignes 4 à 70) |
| [`07d/rejeu-bloc.sh`](../../07d-deb-go126/rejeu-bloc.sh) | bloc deb du rejeu de zéro | graine et dépôt `sbuild-debian13` (lignes 91 à 211, 546, 548) |

Les pipelines `sample-app-deb*` et `prefetch-deb-sample-app` ne nomment pas la suite : elles passent par les tâches.

## Conséquences à nommer (aucune n'est demandée par ce cadrage)

- **Nouvelles tâches signées** : des variantes bookworm de `prefetch-deb`, de `construire-builder` et de `construire-deb`, sur le modèle de C2. Il faut donc ajouter leurs références à la liste de la porte (`taches.yml`) et la poser dans la ConfigMap : c'est un **accord de politique** à part. La règle de la porte elle-même reste hors de cette brique.
- **Nouvelles pipelines signées** et une **nouvelle image de build** dans Zot (nom à choisir, par exemple `sbuild-debian12`) : écriture dans le vrai Zot, accord nommé.
- **Un verrou bookworm** et une entrée de changelog pour bookworm : sources du paquet propres à la cible.
- **Un instantané daté de bookworm** sur `snapshot.debian.org` (J1, P8 tenue : `InRelease` du 11/07/2026, `Suite: oldstable`, aucun `Valid-Until`).
- **Additif à l'ADR 0002**, qui ne couvre ni Debian ni Ubuntu (ligne 57).
- **Vérificateurs de bookworm** (point 7) : apt et gpgv de bookworm, non relevés.
- **Rejeu de zéro et rejeu indépendant** : le bloc deb et `rebuild_deb.sh` ne connaissent que trixie. Les étendre, ou laisser la cible hors du rejeu, est une décision à prendre à part.
- **Grafana** (point 8) : les builds de la cible doivent y être consultables, comme ceux de la 07d.

## Points laissés pour plus tard

- **Point 5** (deux builds ou davantage) : il dépend de la forme du build et se pose après la question 3.
- **Point 6** (EL8) et **point 9** (ADR) : sans effet sur Debian 12.

## Questions

Elles sont posées en deux envois, parce que la recommandation de la question 3 dépend de la réponse à la question 2.

**Envoi 1** (questions indépendantes) :

- **Q1, point 1** : quand trancher la place de `sc-stockage` (rétention de Loki, taille du disque) ? Les deux décisions sont déjà en attente depuis le 06/12.
- **Q2, cible** : quelle première cible préparer à sec ? La réponse ne vaut que la préparation.

**Envoi 2** (si Debian 12 est retenue) :

- **Q3, amorce de Debian 12** : la graine `627a3614`, dont la racine est égale à celle de la 06, ou une autre image.

Les recommandations sont écrites au moment de poser chaque envoi, après la relecture du conseiller. Elles ne sont pas fixées ici.
