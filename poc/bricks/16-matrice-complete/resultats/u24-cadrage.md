# Brique 16 : cadrage à sec de la cible Ubuntu 24.04 (noble)

Ce cadrage a été écrit le 10/12/2026, à partir de 20:42:13Z (`date -u`). Il suit le « continue » du propriétaire de 20:38:42Z (journal de la session), lui-même venu après le choix « Ubuntu 24.04 (Reco.) » ([`cible-suivante-question.md`](cible-suivante-question.md)).

Ce cadrage repose sur une **lecture locale seulement** : le dépôt et les résultats archivés. Il n'y a eu aucune requête externe, aucun ssh, aucun `kubectl`, aucune VM, aucune lecture du vrai Zot ni de Grafana. Le conseiller a relu la direction avant l'écriture.

Le modèle est [`d12-cadrage.md`](d12-cadrage.md).

## L'amorce d'Ubuntu a déjà été tranchée le 05/12

**Correction** : la question du 10/12 disait « amorce à choisir ensuite ». C'est inexact. L'amorce a été tranchée le 05/12 :

- **Voie A**, « A, amorce native (Reco.) », réponse à 2026-12-04T23:04:39Z ([`q-base-options.md`](q-base-options.md), ligne 71). Chaque cible a sa propre amorce, épinglée par digest. Pour noble, c'est `ubuntu:noble`.
- **Verdict de l'image** : « À surveiller (Reco.) », réponse à 2026-12-05T09:28:29Z ([`verdict-j3.md`](verdict-j3.md), question 3).
  - L'amorce native `ubuntu:24.04` reste celle de A.
  - L'option « Pas d'image Ubuntu » proposait `sbuild-debian13` comme amorce de noble dès ce moment. Elle n'a pas été prise. Elle était décrite comme un « second écart à A, que rien de mesuré ne déclenche pour Ubuntu ».
  - `sbuild-debian13` est resté le **plan de sortie**, non mesuré.

Une note datée est ajoutée dans `cible-suivante-question.md` et dans le README.

## Ce qui a changé depuis le 05/12 (mesuré ou décidé)

1. **La graine est en service** et se reconstruit elle-même au bit près. Le chantier d'auto-amorçage l'a établi aux jalons V et R ([README](../README.md), ligne 118). La graine, c'est `sbuild-debian13@627a3614`, sous `plateforme/graines/sbuild-debian13`.
2. **mmdebstrap 1.5.7 de trixie a bâti une cible plus ancienne : bookworm.** Le constructeur de Debian 12 a une **racine trixie** et un **chroot bookworm** ([`d12-b-predictions.md`](d12-b-predictions.md), ligne 14 : `construire-builder@fda4f065`). Sa couche racine est `999a0ae4`, égale à celle de la graine (même fichier, ligne 119). C'est une autre cible que noble : rien ne s'en déduit pour Ubuntu.
3. **Le point 5 est tranché pour les quatre cibles** (« VSA à sec maintenant », 10/12 à 15:55:37Z). Chaque cible aura un rejeu dans `sc-replay`, la VM `debian-13-generic` du domaine de la 10 ([`replay.sh`](../../10-independent-replay/replay.sh), ligne 87).
4. **La politique de replay de Debian 12 exige l'égalité de la couche du chroot.** On le lit dans [`politique-replay-deb12.md`](../rejeu-d12/politique-replay-deb12.md), ligne 48 : le chroot rebâti dans la VM, avec Go amont, « doit donner la couche du chroot de l'image que nomme la provenance vérifiée. Sinon, le replay est refusé. »
   - Dans la VM, le chroot est bâti par le mmdebstrap de la VM : trixie, 1.5.7-1+deb13u1 ([`d12-rv-dessin.md`](d12-rv-dessin.md), ligne 19).
   - Pour Debian 12, l'égalité a tenu (RV-11 et RV-16), parce que la plateforme passait elle aussi par mmdebstrap 1.5.7, celui de la graine. Seul apt différait : 3.0.4 dans la VM contre 3.0.3 dans la graine.

**Conséquence, lue et non mesurée.** Sous A, le chroot noble de la plateforme serait bâti par le mmdebstrap de noble, dans l'image `ubuntu:24.04`. Celui de la VM le serait par le mmdebstrap de trixie. L'égalité de couche exigée par la politique devrait alors tenir avec deux outils différents, ou bien il faudrait les outils de noble dans le domaine. Aucune de ces deux voies n'est lue. Sous la graine, les deux côtés partagent mmdebstrap 1.5.7, comme pour Debian 12.

Ce fait n'existait pas le 05/12. Il justifie de **rouvrir** la question de l'amorce. Ce n'est pas une question d'ordre.

## Ce que la chaîne de Debian 12 fige, et qu'Ubuntu changerait

C'est un relevé local des fichiers de [`debian12/`](../debian12/) et de [`rejeu-d12/`](../rejeu-d12/). Il est fait à la main, par `grep`, sur `bookworm`, `sbuild-debian1[23]` et `627a3614` : ce n'est pas un inventaire complet comme `d12-inventaire.py`.

| Fichier | Ce qui est figé pour bookworm |
|---|---|
| [`debian12/taches/prefetch-deb.yaml`](../debian12/taches/prefetch-deb.yaml) | suites `bookworm` et `bookworm-security` (lignes 78 et 88) ; chemins admis `pool/main/*.deb` et `pool/updates/main/*.deb` seulement (ligne 104) ; index `main/…` seulement (ligne 91) ; image `plateforme/graines/sbuild-debian13@627a3614` (ligne 59) |
| [`debian12/taches/construire-builder.yaml`](../debian12/taches/construire-builder.yaml) | image de la graine (ligne 60) ; racine trixie (`suite=trixie`) puis chroot `suite=bookworm` sur deux sources (lignes 176 à 178) ; archive `opt/sbuild/bookworm-amd64.tar` (lignes 193 et 194) ; Go amont ajouté au chroot (ligne 185) |
| [`debian12/taches/construire-deb.yaml`](../debian12/taches/construire-deb.yaml) | image `builds/builders/sbuild-debian12@5b257f00` (ligne 10) ; `sbuild … --chroot=/opt/sbuild/bookworm-amd64.tar --dist=bookworm` (ligne 66) |
| [`debian12/packaging/debian/changelog`](../debian12/packaging/debian/changelog) | `1.0.0-4~deb12u1`, suite `bookworm` |
| [`debian12/packaging/debian/control`](../debian12/packaging/debian/control) | `Build-Depends: debhelper-compat (= 13), nodejs` (ligne 5) |
| `debian12/verrou-deb.txt`, `debian12/chroot-bookworm.txt` | versions et liste de bookworm |
| [`rejeu-d12/`](../rejeu-d12/) | politique, `rebuild_deb.sh`, `verifier_deb.py` et `vsa_deb.py` pour bookworm |

Les noms des dépôts suivent le précédent B2 (« Nouveaux dépôts (Reco.) », [`d12-dessin.md`](d12-dessin.md), ligne 169) : `sample-app-deb12` et `sbuild-debian12`. Pour noble, les noms sont à proposer dans les prédictions (par exemple `sample-app-ubuntu2404`). Le précédent vaut pour les trois autres cibles.

## Non lu, à relever avant tout build

Rien de ce qui suit ne vient de mémoire. Chaque point demandera un relevé, sous accord nommé quand il passe par le réseau.

- **Composants** : le filtre de `prefetch-deb` n'admet que `pool/main` et `pool/updates/main`. Le composant de `nodejs` et des autres paquets du chroot dans noble n'est pas lu.
- **Poche de sécurité** : noble a-t-il un `noble-security` sur `snapshot.ubuntu.com`, et sur le même arbre que `noble` ? Ce n'est pas lu. J2 l'avait laissé de côté (ligne 14).
- **`Valid-Until`** : il est absent des `InRelease` de `noble-updates` (J2, Q9). Pour `noble` et `noble-security`, ce n'est pas relevé.
- **Go** : versions de `golang-go` et des `golang-1.x` dans noble et ses poches, face au `go 1.24` de `go.mod`. Pour bookworm, c'est le Go amont qui a servi, faute de mieux.
- **nodejs** : sa version dans noble et sa santé au doc 04, comme l'étape « santé » de bookworm ([`d12-sante-predictions.md`](d12-sante-predictions.md)).
- **Clé d'archive d'Ubuntu** :
  - aujourd'hui, elle n'est ancrée que par le paquet `ubuntu-keyring` de l'hôte (J2, part A, `VALIDSIG …871920D1991BC93C`) ;
  - aucun second canal n'a été lu ;
  - sa présence dans la graine et dans la VM n'est pas lue.
- **mmdebstrap 1.5.7 de trixie vers noble** n'est pas mesuré, ni sur la plateforme, ni dans la VM.
- **Santé de la distribution** au doc 04 : durée de support de noble, comme pour bookworm. La question de savoir si le point 2 demande un verdict pour la distribution elle-même reste ouverte (d12-cadrage, section « Conséquences »).
- **Coût disque d'une cible** : non relevé pour Debian 12. Aucune mesure préalable n'est proposée.

## Conséquences à nommer (aucune n'est demandée par ce cadrage)

- **Tâches et pipelines signées** pour noble, sur le modèle de `debian12/`, avec un pod d'essai avant leur signature et un `--dry-run=server` pour tout objet neuf.
- **Liste de la porte** (`taches.yml`) : y ajouter ces tâches est un **accord de politique** à part. La règle de la porte reste hors de cette brique.
- **Nouvelle image de build** et nouveaux dépôts dans Zot : écritures dans le vrai Zot, sous accord nommé.
- **Additif à l'ADR 0002**, qui ne couvre ni Debian ni Ubuntu (ligne 57).
- **Rejeu dans `sc-replay`** : une variante de `rejeu-d12/` pour noble, avec sa politique à figer et sa VSA, comme pour Debian 12.
- **Grafana** : les builds de la cible doivent y être consultables (point 8).
- **Secret « lien »** : il expire au plus tard le 2026-12-11T13:24:43Z. Les signes de noble en demanderont un neuf.

## Question : rouvrir l'amorce d'Ubuntu ?

La réponse ne vaut que la préparation à sec : rien n'est tiré ni lancé.

| Option (libellé) | Contenu | Prix lu |
|---|---|---|
| **« Graine pour noble (Reco.) »** | On rouvre la décision du 05/12. La graine `sbuild-debian13@627a3614` sert d'amorce à noble, comme à bookworm : racine trixie, chroot noble. `ubuntu:24.04` n'est ni tiré ni épinglé ; son verdict au doc 04 reste inscrit, sans usage. | C'est un écart à A, écrit comme tel. Non mesurés : mmdebstrap 1.5.7 vers noble, et la clé d'Ubuntu en entrée fixée. **Repli** : si l'amorçage croisé échoue, la cible retombe en A ([`q-base-options.md`](q-base-options.md), option B, dernière ligne). Gain : la VM et la plateforme partagent le même outil, ce qui sert l'égalité de couche qu'exige la politique. |
| **« Garder ubuntu:24.04 (A) »** | La décision du 05/12 s'applique. L'image est tirée et épinglée sous accord nommé. Une famille de tâches neuve bâtit une racine noble. | Image tirée et épinglée (accord de téléchargement). Constructeur neuf, alors que la chaîne de Debian 12 ne serait reprise qu'en partie. L'égalité de couche avec un chroot rebâti par le mmdebstrap de trixie n'est pas lue, ni la façon d'amener les outils de noble dans le domaine. |

**Recommandation : « Graine pour noble (Reco.) ».** Le point 5 et la politique de replay rendent l'égalité de couche obligatoire entre la plateforme et la VM. La graine est la seule amorce qui place le même mmdebstrap des deux côtés, comme pour Debian 12. L'image Ubuntu n'apporte pas de gain mesuré qui compense un constructeur neuf. C'est une réouverture : le propriétaire peut garder A.

## Suite, après la réponse

Quelle que soit l'option, la première étape est un **relevé** sur le modèle de [`d12-releve-predictions.md`](d12-releve-predictions.md), avec prédictions et accord nommé. Il porte sur :

- les `InRelease` datés de noble (et de sa poche de sécurité si elle existe) ;
- les composants ;
- les versions de Go et de nodejs ;
- la clé d'archive.

Hôte prévu : `snapshot.ubuntu.com`. Un second canal pour la clé sera proposé à part.

## Relectures

- Le conseiller a relu la direction avant l'écriture.
- La relecture du fichier se fait après le commit.
