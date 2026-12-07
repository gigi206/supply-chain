# Brique 16 : cadrage à sec d'une première cible, Debian 12

Écrit le 07/12/2026 sur le « continue » du propriétaire (2026-12-07T08:08:23Z), qui ne vaut que la préparation à sec. **Lecture locale seulement** : dépôt, résultats archivés de J1, J2, G1 et du chantier d'auto-amorçage. Aucune requête externe, aucun ssh, aucun `kubectl`, aucune lecture du vrai Zot. Direction relue par le conseiller avant l'écriture.

Le modèle est le cadrage de la cascade ([`c-cadrage.md`](../auto-amorcage/c-cadrage.md)). Ce cadrage ne tranche rien : la cible, l'amorce et la chaîne Go font chacune l'objet d'une question.

## Pourquoi une première cible

- Le point 1 ([relu le 07/12](p1-marge-0712.md)) ne bloque pas une cible seule : environ 0,97 Go pour une cible deb, face à 5,89 Go de marge sous l'alerte. Il bloque les quatre ensemble.
- Le build réel d'une cible donne le **coût mesuré par cible**, que la lecture ne peut pas donner. C'est ce chiffre qui dimensionnera le disque, si le propriétaire choisit de l'agrandir.

## Choix de la cible : le critère qui tranche

Le critère est le suivant : **sous l'amorce retenue, la cible se prépare-t-elle sans nouvelle image externe à télécharger ni à épingler ?** Lu dans le README de la 16 (ligne 116). Le plan de sortie d'Ubuntu emploie lui aussi `sbuild-debian13`, mais ce n'est pas l'amorce retenue pour Ubuntu.

| Cible | Amorce retenue | Image externe à tirer ? |
|---|---|---|
| Debian 12 | `sbuild-debian13`, l'image du constructeur (« sbuild-debian13 (Reco.) », 2026-12-04T23:33:16Z) | **Non** : la graine `627a3614` est déjà dans Zot et dans le cache de l'hôte (G1) |
| Ubuntu 24.04 | image Ubuntu, « À surveiller », chemin critique | **Oui** : « digest non épinglé » |
| AlmaLinux 9 | `docker.io/library/almalinux`, « À surveiller », chemin critique | **Oui** : « digest non épinglé » |
| CentOS Stream 10 | image reliée au compose du 30/11, « À surveiller » | **Oui** : « digest non épinglé » |

**Sous l'amorce retenue, Debian 12 est la seule cible qui remplit le critère.** Elle reprend aussi le plus de la chaîne en service : sbuild, mmdebstrap, `snapshot.debian.org` et la 07d.

## Trois inconnues, écrites en face

1. **mmdebstrap de trixie vers bookworm n'est pas mesuré.** C'est mmdebstrap 1.5.7, celui de la racine de l'image, qui installe une racine bookworm ([`verdict-j3.md`](verdict-j3.md), ligne 57).
2. **Le troisième signataire de l'`InRelease` de bookworm n'a pas d'ancre dans le dépôt.** C'est `F8D2585B8783D481`, la clé « release 12 » ([`j2-predictions.md`](j2-predictions.md), ligne 33).
   - J2 l'a lue par deux canaux, ftp-master et salsa, avec la même empreinte (Q4 tenue, ligne 162).
   - Les deux autres signataires sont ancrés par le banc OBS (Q3).
   - Le trousseau que le build de bookworm acceptera reste à écrire (point 7).
3. **L'image décidée n'a pas de digest, et celle de la 06 n'est plus servie.**
   - La décision du 04/12 nomme « l'image `sbuild-debian13` de la 06 », **sans digest** ([`verdict-j3.md`](verdict-j3.md), ligne 89 ; ligne 53 : « aucun n'est dit en service »). `749d746c` n'y figure pas.
   - [`estimation.md`](../auto-amorcage/estimation.md), ligne 15, écrit à tort que la décision nomme `749d746c` ; une note datée y est ajoutée. Ce digest, le constructeur de la 06, n'est plus servi par Zot (404 relevé en G1).
   - La graine `627a3614` est le constructeur de la 07d, Go amont compris dans le chroot. Sa couche racine, qui porte mmdebstrap 1.5.7, est `999a0ae4…` : elle est **égale à celle de la 06** ([`g1-predictions.md`](../auto-amorcage/g1-predictions.md), ligne 22).
   - **Aucune seconde option réelle** :
     - `debian:bookworm-slim` vient de debuerreotype, « Risqué » au 09/12, donc exclu pour un nouvel usage (doc 04, ligne 137) ;
     - rebâtir un constructeur sans Go amont, comme celui de la 06, demanderait une nouvelle tâche et une nouvelle image, sans gain pour mmdebstrap, dont la racine est la même.
   - `estimation.md` (ligne 15) dit que ce passage « revient au propriétaire ». Faute d'alternative, c'est un oui ou non au sens de l'accord du 18/11 : **la session retient la graine `627a3614`, pour la préparation à sec seulement et pour Debian 12 seulement**. Le plan de sortie d'Ubuntu n'est pas concerné. Le propriétaire peut refuser.

## Point 4 : quelle chaîne Go

- `poc/sample-app/go.mod` exige `go 1.24`.
- Dans la 07d, le paquet ne déclare aucune dépendance de construction sur Go (`Build-Depends: debhelper-compat (= 13), nodejs`). Go amont 1.26.11 est posé dans le chroot, sous `/usr/local/go` (`pipeline-go.sh`, ligne 379).
- **Go de bookworm : aucun index de bookworm n'a été lu par le PoC.** La version de `golang-go` dans bookworm, et dans ses rétroportages, n'est donc pas établie ici. Si elle est inférieure à 1.24, « Go de la distribution » n'est pas une option réelle. **À lire dans l'index avant toute question** : c'est une requête externe, à faire avec les relevés de la première étape.
- L'emploi de l'archive de Go amont de la 07d dans un chroot bookworm n'est pas mesuré.

## Inventaire de ce qui fige `trixie` dans la chaîne deb en service

### Relevé complet à HEAD

Le premier relevé de ce cadrage (`7319cf63`) ne couvrait que la 07d et le chantier, sans le dire. Le conseiller l'a relevé après ce commit. Le relevé complet est fait par [`d12-inventaire.py`](../d12-inventaire.py) : écrit en `a62b6977`, retouché après relecture en `9be5bc08`, lancé à 2026-12-07T08:19:13Z, code 1 ; journal [`d12-inventaire.log`](d12-inventaire.log). Ses classes ont été écrites avant le lancement.

**Passe 1**, sur la suite et l'image (`trixie|bookworm|sbuild-debian13|debian13|debian-13`) : 1 906 lignes dans 422 fichiers, dont 1 434 lignes dans 299 fichiers de texte ou de journal.

| Zone | Fichiers | Ce qui est nommé |
|---|---|---|
| Porte de la 08 | `taches.yml` (5 lignes), `porte_test.rego` (1) | 5 lignes de commentaire dans `taches.yml` ; dans `porte_test.rego`, l'URI d'un `InRelease` de trixie, donnée d'un cas de test (ligne 305) ; **aucune règle de `porte.rego`** |
| Brique 09 | 8 scripts de mesure (`o2*.sh`, `o4.sh`, `releve-*.sh`, `banc-depot-deb.sh`) | étapes closes et relevés ; aucun fichier signé |
| Rejeu indépendant | `10/replay.sh` (1), `07d/rejeu/` | `replay.sh` (ligne 87) : image de la VM de rejeu, `debian-13-generic`, pas la chaîne ; `07d/rejeu/` : chroot et suite trixie (au tableau ci-dessous) |
| 20 | `sante-openssl.sh` (3) | relevé de santé, sans lien avec la chaîne |
| Autres briques (03, 05, 07a, 07c, 08 hors politique, 08c, 14, 15) | 12 fichiers | scripts de relevé et de banc |

**Écart** : 4 fichiers hors de `poc/bricks` tombent HORS CLASSE, le script n'ayant pas prévu ce cas. Lus après coup :

- `poc/benchmarks/konflux/preparer.sh` et `poc/benchmarks/obs/depots.sh` : bancs archivés ;
- `poc/benchmarks/obs/projets/Debian-13.meta.xml` : projet du banc OBS ;
- `poc/packaging/debian/changelog` : suite `trixie` sur 4 entrées. La 07d a son propre `packaging/` ; le lien entre les deux n'est pas lu.

**Passe 2**, sur les noms de la chaîne deb (tâches, pipelines, dépôts), limitée à la porte, à la 09, au rejeu indépendant, à l'observabilité, à `zot.json` et à la tsa : 116 lignes dans 28 fichiers. **Limite** : la 07a (scans et VEX rangés par dépôt), la 08 hors politique et la 08c ne sont pas dans cette passe. **C'est elle qui donne le prix de la cible.** Ces noms servent de clé hors de la chaîne deb :

- **porte** ([`porte.rego`](../../08-trust-plane/politique/porte/porte.rego)) :
  - `_constructions := {"construire-image", "construire-deb"}` (ligne 55) ;
  - `task_ref(q).name == "prefetch-deb"` (ligne 187) ;
  - `_appariement := {"construire-deb": "preparer-deb"}` (ligne 214) ;
  - fermeture reconnue sous `builds/fermetures/` (ligne 164) ;
- **09** (`o5-signes.py`, lignes 46 à 49) : dépôts `signes/sample-app-deb` et `builds/sample-app-deb` ;
- **20** : `recalcul.py` (ligne 41) compte les produits `sample-app`, `sample-app-deb`, `sample-app-rpm` ; `releve-zot.sh` (lignes 32 à 34) range les dépôts par préfixe ;
- **Zot** : `zot.json` (ligne 143) donne les droits sur `builds/fermetures/**`.

**Lecture** :

- Des variantes bookworm qui **gardent les noms** des tâches (`prefetch-deb`, `construire-builder`, `construire-deb`) et publient sous les **mêmes dépôts**, par nouveau digest et nouvelle étiquette comme C2 l'a fait, ne sont **pas exclues par ces clés**. Leur **cohabitation** avec la chaîne trixie n'est pas lue :
  - deux suites dans le dépôt apt signé de la 09 ;
  - la même version `1.0.0-4` sous les mêmes dépôts ;
  - `verifier_deb.py`, qui fige `sbuild-debian13` ;
  - les attendus de `releve-zot.sh`.
- **De nouveaux noms** (par exemple `construire-deb-bookworm`, `sample-app-deb12`) toucheraient :
  - `porte.rego` : or la porte reste hors de cette brique ;
  - les dépôts de la 09 ;
  - les produits de la 20.
- Ce choix se posera avec le dessin des tâches, pas avant.

### Fichiers de la chaîne en service

Fichiers de la chaîne deb en service (classes H et J du relevé, et scripts de mesure de la 07d qui l'éprouvent). La 06 n'est pas détaillée ici : elle est close, et ses scripts tombent en classe I.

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
- **Doc 04, point 2** : le doc 04 n'a d'entrée pour **aucune distribution en tant que telle**, ni Debian, ni Rocky. Il juge seulement les images de base et les outils. Pour bookworm, aujourd'hui `oldstable` (J1, P8), la durée du support de sécurité n'est pas lue. Que le point 2 demande un verdict pour la distribution elle-même reste à dire avec le propriétaire.

## Points laissés pour plus tard

- **Point 5** (deux builds ou davantage) : il dépend de la forme du build et se pose avec le dessin des tâches.
- **Point 6** (EL8) et **point 9** (ADR) : sans effet sur Debian 12.

## Questions

L'amorce n'est plus une question : la graine est retenue sans alternative (inconnue 3), si Debian 12 est choisie. **Envoi 1**, deux questions indépendantes :

- **Q1, disque de `sc-stockage`** : agrandir ou non ? Le choix seul ; taille et action sur la VM en accord nommé à part.
- **Q2, cible** : quelle première cible préparer à sec ? La réponse ne vaut que la préparation.

**Envoi 2, seulement si le disque est refusé** : la rétention de Loki (30 ou 15 jours), parce que sa recommandation dépend de Q1. Si le disque est accepté, D13 (a) reste en vigueur, sans question. Prix et dépendance : [`p1-marge-0712.md`](p1-marge-0712.md).

Les recommandations sont écrites au moment de poser l'envoi, après la relecture du conseiller. Elles ne sont pas fixées ici.

## Réponses du propriétaire (envoi 1)

Question posée à 2026-12-07T08:28:40Z, réponses reçues à 08:33:07Z (heures du journal de la session, tronquées à la seconde) :

- **Disque** : « **Agrandir (Reco.)** », verbatim. Le choix seul : la taille et l'action sur la VM feront un accord nommé à part. L'envoi 2 (Loki) n'est donc pas posé : D13 (a), soit 30 jours, reste en vigueur.
- **Cible** : « **Debian 12 (Reco.)** », verbatim. Préparation à sec seulement. La graine `627a3614` est retenue pour amorce (inconnue 3), le propriétaire ne l'ayant pas refusée.

Suite à préparer à sec, chaque geste sous son propre accord :

- l'accord nommé de l'agrandissement (taille, gestes sur la VM, prédictions sur le modèle d'AG1 à AG5 de la 05) ;
- pour Debian 12, un premier relevé : version de Go dans bookworm et ses rétroportages, et instantané daté de bookworm ; puis le dessin des variantes de tâches, noms gardés ou non.
