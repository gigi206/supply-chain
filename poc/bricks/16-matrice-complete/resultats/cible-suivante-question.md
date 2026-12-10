# Brique 16 : choix de la cible suivante, question préparée à sec le 10/12/2026

Écrite après le « continue » du propriétaire (10/12, après `/compact`), à partir de 2026-12-10T20:23:23Z (`date -u`). Ce « continue » ne vaut que la préparation à sec. **Lecture locale seulement** : le dépôt et les résultats archivés. Aucune requête externe, aucun ssh, aucun `kubectl`, aucune VM, aucune lecture du vrai Zot ni de Grafana. Le conseiller a relu la direction avant l'écriture.

## Où en est la matrice

- **Debian 12 est faite**, rejeu indépendant compris :
  - deb `ca044da7` construit sous Tekton ;
  - signes publiés ;
  - rejeu dans `sc-replay` PASSED ;
  - VSA `cd2174f3` poussée sous `builds/vsa/sample-app-deb12` ;
  - la porte admet le deb ;
  - VM et réseau arrêtés à 20:14:24Z.

  Le détail est dans [`d12-rv-dessin.md`](d12-rv-dessin.md).
- **Restent** : Ubuntu 24.04, AlmaLinux 9 et CentOS Stream 10. EL8 est seulement documenté (seuil, README de la 16, ligne 3).
- **Le point 5 est tranché pour les quatre cibles** (« VSA à sec maintenant », 15:55:37Z, [`d12-suite-question.md`](d12-suite-question.md)) : chaque cible aura un rejeu indépendant dans `sc-replay` et une VSA.

## Le critère du 07/12 ne départage plus

Le cadrage de Debian 12 ([`d12-cadrage.md`](d12-cadrage.md), lignes 14 à 23) posait la question ainsi : la cible se prépare-t-elle, sous l'amorce retenue, sans nouvelle image externe à tirer ni à épingler ? Les trois cibles restantes **échouent toutes** à ce critère : chacune a pour amorce retenue une image au « digest non épinglé » (README de la 16, ligne 116). Deux autres critères restent. Ils sont lus ci-dessous, chacun avec son prix.

### Critère 1 : reprise de la chaîne deb qui vient d'être tenue

Seule **Ubuntu 24.04** est une cible deb. Elle reprendrait ce que Debian 12 a mis en place et éprouvé :

- sbuild ;
- les tâches et la pipeline variantes ;
- le générateur du rejeu ([`../d12-rv-copie.py`](../d12-rv-copie.py)) ;
- la politique de replay ;
- le chemin de la VSA et de la porte.

L'**amorce retenue** d'Ubuntu est l'image Ubuntu (« À surveiller », chemin critique, réponse du 05/12 à 09:28:29Z ; doc 04, lignes 137 et 224). Son plan de sortie est `sbuild-debian13`, l'image qui a servi d'amorce à Debian 12, mais il **n'est pas mesuré**. Sous l'une comme sous l'autre amorce, Ubuntu reste une cible deb : le critère 1 vaut dans les deux cas. Le choix de l'amorce sera une question à part, posée après celle-ci.

L'instantané d'Ubuntu honore l'horodatage pour `noble-updates` (J2, Q8 tenue, [`j2-predictions.md`](j2-predictions.md), ligne 166). Un `InRelease` est valide par `…871920D1991BC93C`.

### Critère 2 : l'inconnue du rejeu rpm, à payer tôt ou tard

- **Aucun rejeu rpm n'a été trouvé.** Les motifs `sc-replay`, `replay.sh`, `builds/vsa` et `vsa` ont été cherchés dans les scripts, les `.py` et les `.md` de la 05, de la 07c et de la 10. Aucune occurrence ne concerne un rejeu de rpm. La seule occurrence de la 05 est `m4a.sh` (ligne 154), qui recopie le fichier `vsa.sh` de la porte.
- **Dépôts de VSA nommés dans le dépôt** : `builds/vsa/sample-app` (image Go), `builds/vsa/sample-app-deb` et `builds/vsa/sample-app-deb12`. Aucun n'est un rpm.
- **La 20 l'écrit** ([README de la 20](../../20-kpi/README.md), ligne 131) : « le rpm non plus tant qu'il n'a pas de VSA ».
- **AlmaLinux 9 et CentOS Stream 10 sont deux cibles rpm.** La première des deux qui sera choisie devra payer un rejeu rpm neuf dans `sc-replay` :
  - mock dans une VM `debian-13-generic` ([`replay.sh`](../../10-independent-replay/replay.sh), ligne 87) ;
  - le transport de la fermeture rpm ;
  - une politique de replay pour le rpm.

  Rien de tout cela n'est lu ni mesuré.
- **AlmaLinux 9** est la plus proche du rpm en service (Rocky 9, 05 : mock, `builders/mock-rocky9`). Son plan de sortie est l'amorce Rocky 9 en service, non mesurée. Sa source figée n'est pas couverte : l'ADR 0002 couvre Rocky 9.7 seulement (README de la 16, ligne 41).
- **CentOS Stream 10** :
  - EL10, distribution continue ;
  - image reliée au compose `CentOS-Stream-10-20261130.0` (J5) ;
  - verdict « À surveiller » par précédent, sur des appuis partiels ;
  - plan de sortie : amorçage croisé par une image Rocky 9, non mesuré.

  C'est la cible la plus éloignée de la chaîne en service.

## Faits non lus

Ces faits sont écrits ici pour mémoire. Aucun n'est mesuré :

- **Version de Go** dans noble (et `noble-updates`), dans AlmaLinux 9 et dans CentOS Stream 10, face au `go 1.24` qu'exige `poc/sample-app/go.mod`.
  - Seul Rocky 9.7 est lu : `1.25.9-1.el9_7` dans `vault` ([README de la 05](../../05-rpm-mock/README.md), ligne 349).
  - Pour Debian 12, le Go de la distribution ne convenait pas (Go 1.23.5 au plus) : c'est le Go amont qui a servi.
- **Source figée** d'AlmaLinux et de Stream (point 3 du README) : forme, durée de conservation et signatures.
- **Outillage rpm** (mock, rpm, createrepo_c) dans la VM de rejeu.
- **Coût disque d'une cible** : non relevé pour Debian 12. La dernière marge **mesurée** sous l'alerte de `sc-stockage` vaut 14,09 Go, le 07/12 après l'agrandissement ([`p1-marge-0712.md`](p1-marge-0712.md), ligne 87). Elle date d'avant les builds de Debian 12. Aucune mesure n'est proposée ici.

## Temps et règle des 2×

- [`chrono.tsv`](chrono.tsv) n'avait **aucune ligne du 10/12**. C'est un **écart**. Les 19 passages du 10/12 (`d12-rv-*.log`, incident compris) y sont ajoutés après coup, depuis l'en-tête et le pied de chaque journal. Les heures des questions et des réponses du 10/12 sont dans [`d12-rv-dessin.md`](d12-rv-dessin.md) et [`d12-suite-question.md`](d12-suite-question.md), pas dans le chrono.
- **Borne haute calendaire** : du 04/12 à 22:00:45Z (réponse d'ouverture) au 10/12 à 20:14:24Z (fin de l'envoi 7), il s'est écoulé 5 jours 22 h 13 min 39 s, soit 142,2 h. Cette borne compte les nuits, les pauses et le chantier d'auto-amorçage.
- L'estimation est de 4 pw, et le seuil des 2× de 8 pw. Les documents lus ne disent pas combien d'heures vaut une pw : la règle n'est donc pas jugée ici.

## Question : quelle cible ensuite ?

La réponse ne vaut que la préparation à sec de la cible choisie : son cadrage, puis ses relevés, chacun avec ses prédictions et son accord nommé. Rien ne démarre : aucune VM, aucun tirage d'image, aucune requête externe, aucun pod.

| Option (libellé) | Contenu | Prix lu |
|---|---|---|
| **« Ubuntu 24.04 (Reco.) »** | Cible deb, en reprise de la chaîne de Debian 12 | Amorce à choisir ensuite (image Ubuntu, ou `sbuild-debian13` non mesuré). Clé d'archive d'Ubuntu, instantané `snapshot.ubuntu.com`, version de Go non lue. Le rejeu rpm reste à payer plus tard, avec AlmaLinux ou Stream. |
| **« AlmaLinux 9 »** | Première cible rpm, la plus proche de Rocky 9 | Rejeu rpm neuf dans `sc-replay`, jamais fait. Source figée hors de l'ADR 0002 : un additif sera peut-être nécessaire (point 9). Image `docker.io/library/almalinux` non épinglée, ou amorce Rocky 9, non mesurée. |
| **« CentOS Stream 10 »** | La plus éloignée : EL10, continue | Toutes les inconnues d'AlmaLinux. En plus : figer une distribution continue (point 3), un nouvel EL et un verdict sur appuis partiels. |

**Recommandation : « Ubuntu 24.04 (Reco.) ».** C'est la seule cible qui reprend la chaîne deb tenue de bout en bout aujourd'hui, et ce sous l'une comme sous l'autre amorce. Le rejeu rpm reste une inconnue réelle, à payer avec AlmaLinux ou Stream. Le budget ne presse pas de le payer d'abord : la borne calendaire est de 142,2 h, et elle compte le chantier d'auto-amorçage, qui a son propre budget. Le propriétaire peut préférer « AlmaLinux 9 » pour lever le rejeu rpm plus tôt.

## Hors de la question

- **Amorce d'Ubuntu** (image Ubuntu ou `sbuild-debian13`) : second envoi, si Ubuntu est choisie.
- **Correctif durable de l'incident `sc-stockage`** : deux pertes de bail DHCP en 8 jours, cause non établie. C'est une décision à part. La cible suivante utilisera Zot, donc `sc-stockage`.
- **Réserve « scan planifié »** de Debian 12 : les passages du CronJob `scan-sample-app-deb12` ne sont pas relus. Celui du 10/12 a été perdu pendant l'incident. Les relire demande `kubectl` et Grafana, sous un accord nommé.
- **RV-42 « en partie »** (VM déduite) : reste tel quel dans [`d12-rv-dessin.md`](d12-rv-dessin.md).
- **Secret « lien »** : il expire au plus tard le 2026-12-11T13:24:43Z. Les signes de la cible suivante en demanderont un neuf, sous un accord nommé.
- **Poussée** : rien n'est en attente depuis `696af0d2`, à part ce fichier et le chrono. La poussée reste une question à part.

## Relectures

- Le conseiller a relu la direction avant l'écriture.
- La relecture du fichier se fait après le commit.
