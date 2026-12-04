# Brique 17 : hermeticity-trace (**close le 04/12/2026 avec réserves** ; ouverte le 03/12/2026, J1 à J3 faits, Tetragon « Sain » au doc 04, point 2 tranché, essai complet par la voie « politiques », J4 fait, variante `kube-system` pour Tetragon, J5 à J7 faits : Tetragon voit les processus et les connexions dans l'invité ; voies vers le seuil préparées à sec ; voie 1, « Essai signé », retenue et préparée à sec ; J8 fait : schéma du prédicat relevé ; J9 fait : événements et sujet de l'essai, parent juste après l'agent ; convertisseur écrit et éprouvé ; J10 : clé `trace` ; J11 : trace signée et vérifiée, secret révoqué, clé supprimée)

Seuil (README racine, ligne 137) : « Trace Tetragon `runtime-trace` signée ». Estimation : 1,5 pw (règle des 2× : 3 pw).

## Ouverture

Ouverte le 03/12/2026 sur « 17 (trace Tetragon) », verbatim. C'est la réponse du propriétaire, à 2026-12-03T20:08:18Z (heure du message dans le journal de la session, tronquée à la seconde), à la question « La 13b est en attente. Quelle est la priorité maintenant ? ». Choix proposés : 15, 17 et 16, sans recommandation ; chaque option ne valait qu'une ouverture à sec.

Cette réponse choisit la brique et un **cadrage à sec**, rien de plus. Elle ne vaut :

- ni téléchargement, ni requête externe ;
- ni installation (Tetragon compris) ;
- ni changement de configuration du cluster ou des VM ;
- ni pod, ni Job dans le cluster ;
- ni signature ;
- ni écriture dans le vrai Zot ;
- ni mise en service.

Elle ne tranche aucun des points ouverts plus bas.

Le temps passé est relevé dans [`chrono.tsv`](resultats/chrono.tsv), pour que la règle des 2× puisse être jugée.

## Le seuil à la lettre, face à l'existant (lu, non mesuré ici)

| Seuil | État lu sur cette branche | Source |
|---|---|---|
| Tetragon | *Additif du 03/12/2026 : « Sain » au doc 04 par décision du propriétaire (20:29:06Z), [grille](resultats/verdict-tetragon.md).* **Employé nulle part, sans verdict au doc 04** (`git grep -il tetragon` : docs, liste de santé `tools/health/projects.tsv`, et le README de l'infrastructure, qui note pour le laptop un noyau avec BTF, « compatible […] plus tard, Tetragon » ; le noyau de `sc-build` n'est pas lu). Une seule ligne au relevé Scorecard (n/d), aucune ligne de verdict. L'exigence du doc 04 (ligne 4) n'admet que des projets jugés actifs et maintenus : **un verdict du propriétaire vient donc avant tout usage**. La 08c le dit pour son propre périmètre : « Aucun n'entre dans cette brique sans passage au doc 04 ». Le doc 00 note qu'il faut le CLI Scorecard et un jeton pour son score | [doc 04](../../../docs/04-sante-projets.md), lignes 4 et 85 ; [README de la 08c](../08c-durcissement/README.md), ligne 1298 ; [doc 00](../../../docs/00-etude-existant.md), ligne 378 ; [README de l'infrastructure](../../infra/README.md), ligne 16 |
| `runtime-trace` | **Aucune trace produite.** Le doc 00 prévoit « une trace Tetragon au format in-toto `runtime-trace`, signée hors du build, plus le replay indépendant », comme troisième élément de la preuve d'hermétisme. Il ajoute : « Une trace « vide » seule reste une preuve faible ». Le prédicat in-toto n'est pas relu ici. *Additif du 03/12/2026 : relu par J1 (v0.2, sans producteur nommé)* | [doc 00](../../../docs/00-etude-existant.md), lignes 172 à 178 ; [docs/01](../../../docs/01-exigences.md), ligne 102 |
| Signée | **Rien de signé pour une trace.** Les clés du PoC suivent l'ADR 0003, accepté le 02/12. Aucune clé n'est prévue pour une trace | [index des ADR](../../../docs/adr/README.md) |
| Les deux autres éléments de la preuve d'hermétisme (doc 00) | **En place, mesurés par d'autres briques.** Prévention : construction sans sortie (test 6 : 36 OK, 0 KO, mais il a tourné avant la pose de `builds-sans-internet`) ; refus des adresses publiques pour tout l'espace `builds` sauf les quatre tâches de prefetch (`builds-sans-internet`, posée et relevée au rejeu du 01/12, sans test 6 sous cette règle). Replay indépendant : brique 10, close. Configuration attestée : non relue ici | [ADR 0001](../../../docs/adr/0001-runtime-isolation.md), décision définitive, ligne « Sortie réseau des constructions » |

## Ce qui pèse sur la trace (lu)

- **Cinq tâches de construction tournent sous Kata, les autres sous runc.** Kata 4.3.1, RuntimeClass `kata` réservée à la zone build. Les cinq tâches de la voie A (`construire-image`, `construire-deb`, `construire-builder`, `construire-rpm`, `construire-racine-rpm`) tournent en pod Kata privilégié, root dans l'invité, `disable_guest_seccomp = true`. **Prefetch et publication tournent sous runc restreint** ([ADR 0001](../../../docs/adr/0001-runtime-isolation.md), décision définitive, ligne « Isolation des constructions »).
- **Hubble lit des flux, pas des processus.** La 19b a écrit à sec, le 20/11 : « Hubble voit des flux par pod, pas par conteneur, ni par processus dans la VM Kata » ([README de la 19b](../19b-journalisation/README.md), ligne 637). L'étape 2 de J7 a ensuite mesuré que les flux d'un pod Kata portent `builds/<pod>` (même README, additif de 22:34:12Z).
- *Lecture de la session, non mesurée* : un agent eBPF sur le nœud voit le noyau de l'hôte. Les processus des cinq tâches sous Kata tournent dans le noyau de la VM invitée. Tetragon posé sur `sc-build` ne verrait donc pas leurs processus, seulement ceux de l'hyperviseur ; il verrait ceux du prefetch et de la publication, sous runc. C'est à vérifier dans la documentation de Tetragon et de Kata, puis à mesurer.
- **L'export de flux de Hubble (J7 de la 19b) n'est pas dans le rejeu** : posé à la main le 20/11, absent de `rejeu.sh` ([docs/03](../../../docs/03-validation-briques.md), ligne 92). Son état dans le cluster n'est pas relu ici.
- **Zot** était injoignable depuis l'hôte le 03/12 à 15:02Z (passage 1 de J2 de la 11, cause non établie). Ce n'est pas remesuré. Publier une trace signée en referrer passerait par lui.

## Points qu'aucun document ne fixe

Ces points sont ouverts. Aucun n'est tranché ici, et la session n'y propose aucun seuil.

1. **Verdict de Tetragon au doc 04.** Il vient avant tout usage (doc 04, ligne 4). S'il entre dans la chaîne de preuve, il est sur le chemin critique, avec un plan de sortie. **Tranché le 03/12/2026 : « Sain »**, verbatim, réponse du propriétaire à 2026-12-03T20:29:06Z, contre la recommandation de la session (« À surveiller ») ; [grille](resultats/verdict-tetragon.md). Chemin critique non tranché.
2. **Kata.** Pour les cinq tâches sous Kata, que doit voir la trace : les processus dans l'invité (un agent dans l'invité, si son noyau le permet), l'hyperviseur, ou seulement les flux réseau du pod ? Voir la lecture de la session plus haut, et la [préparation du point 2](#préparation-du-point-2-lectures-locales-sans-réseau-ni-ssh). **Tranché le 03/12/2026 : « Processus dans l'invité »**, verbatim, réponse du propriétaire à 2026-12-03T20:41:58Z, question posée sans recommandation. Ce choix ne vaut que la préparation à sec : ni installation, ni changement de configuration de Kata ou de `sc-build`. Il fixe l'exigence minimale : la trace doit voir les processus des cinq tâches dans la VM invitée. *Lecture de la session* : il rend le point 4 plus serré, puisque l'agent tournerait dans la VM où le build est root sans seccomp ; dire ce qui garde la trace « signée hors du build » revient au point 4. La faisabilité (noyau `-debug`, place de l'agent, prérequis de Tetragon) n'est pas établie. *Additif du 03/12/2026 : J2 a lu que Tetragon exige BTF, absent du noyau invité posé ; la faisabilité reste non établie.* *Additif du 03/12/2026 : « Essai complet » retenu à sec (21:58:22Z), voir la [préparation de l'essai](#préparation-de-lessai-du-point-2-lectures-du-dépôt-sans-réseau-ni-ssh).*
3. **Contenu de la trace.** Événements retenus (exécutions, connexions, fichiers), filtre par tâche, sujet de l'attestation (artefact construit ou exécution de tâche), lien avec la provenance de Chains.
4. **« Signée hors du build ».** Qui produit le prédicat `runtime-trace` (Tetragon, un outil tiers, ou un convertisseur à écrire), quel composant signe, avec quelle clé (une clé nouvelle dans OpenBao serait un changement de configuration), et où la trace est publiée.
5. **Ce qu'une trace prouve.** Le doc 00 juge faible une trace « vide » seule. Il reste à dire ce qui la rend probante : un témoin positif, comme à J7 de la 19b, ou autre chose.
6. **Couverture.** Toutes les tâches de `builds`, ou les constructions seulement. Les tâches de prefetch ont des sorties permises et tournent sous runc, comme la publication.
7. **Grafana.** Le propriétaire veut tout consultable dans Grafana. Il reste à dire si la trace y va (Loki), et sous quelle forme.
8. **Rejeu.** La pose de Tetragon et de sa trace entre-t-elle dans le rejeu de zéro ?

## Préparation du point 2 (lectures locales, sans réseau ni ssh)

Lectures faites le 03/12/2026 dans le dépôt seul, avant de poser la question (J2, fait ensuite, est une requête externe à part). Rien n'est mesuré dans le cluster.

| Lecture | Ce qu'elle dit | Source |
|---|---|---|
| Noyau de l'hôte `sc-build` | `6.12.113+deb13-amd64` (Debian 13), relevé le 01/12/2026 à 15:16:47Z par le pod runc des essais de Kata. *Additif : relu par ssh le 03/12/2026 vers 22:55Z, inchangé ([journal](resultats/vm-mises-a-jour.log)).* Une autre VM, `sc-replay`, était en `6.12.118+deb13-amd64` dans un relevé de la 07d du 30/11/2026 à 21:38:39Z : les VM n'ont pas toutes le même noyau. **BTF et kprobes de `sc-build` : non lus.** L'inventaire qui teste BTF (`poc/infra/inventaire.sh`) n'a tourné que sur le laptop | [`kata-essais.log`](../08-trust-plane/resultats/kata-essais.log), lignes 11 et 55 (mesures) ; [`e9-releve.log`](../07d-deb-go126/resultats/e9-releve.log), ligne 3 |
| Noyau invité en service | Le shim pointe `vmlinux.container`. Le manifeste de l'installation en fait un lien vers `vmlinux-6.18.56-208`. **Aucun fichier `-debug` n'est copié sous `/opt/kata`** (0 ligne « debug » dans le manifeste). Le noyau en service rend « 6.18.56 » à `uname -r`, sans le suffixe « -208 » : c'est le manifeste qui désigne le fichier. Ce que rendrait le `-debug` n'est pas lu | [`kata-manifeste.txt`](../08-trust-plane/resultats/kata-manifeste.txt), lignes 7 et 25 ; [`kata-verifier.log`](../08-trust-plane/resultats/kata-verifier.log), ligne 25 |
| Passer au noyau `-debug` | `enable_annotations` ne contient pas `kernel` : un pod ne peut pas choisir son noyau. Il faudrait copier le `-debug` sur `sc-build` et changer la configuration du shim, soit deux changements de configuration de la VM, chacun sur accord. **Seule la configuration du `-debug` a été lue dans l'archive** (J1, lecture hors liste) ; la présence de son binaire n'est pas lue (aucune ligne « debug » dans `kata-verifier.log`) | [`kata-verifier.log`](../08-trust-plane/resultats/kata-verifier.log), ligne 30 ; [`kata.sh`](../08-trust-plane/kata.sh), lignes 48 à 59 (fichiers copiés) |
| « Signée hors du build » | Le doc 00 écrit : « une trace **Tetragon** au format in-toto `runtime-trace`, signée hors du build ». Le texte autour ne dit pas où se place le moniteur | [doc 00](../../../docs/00-etude-existant.md), ligne 176 |
| Prérequis noyau de Tetragon | *Additif du 03/12/2026 : lus par J2 (BTF exigé, noyau 4.19 au moins ; [résultats](resultats/j2-predictions.md)).* **Non lus.** Le journal de J1 n'en a qu'une ligne, la FAQ sur le BTF absent des anciennes VM de Docker Desktop. Les lire serait une requête externe, à demander à part | [`j1-tetragon.log`](resultats/j1-tetragon.log), ligne 55 |

*Lectures de la session, non mesurées :*

- **Agent dans l'invité.** Il tournerait dans la VM où le build est root, sans seccomp. Cela tend contre « signée hors du build ». Il demande au moins le noyau `-debug` (deux changements de configuration) ; ce qu'il faudrait changer d'autre (image invitée, conteneur à part dans le pod) n'est pas établi. Cela pèse sur l'estimation de 1,5 pw.
- **Hyperviseur, vu de l'hôte.** Rien ne change dans Kata. Tetragon sur `sc-build` verrait QEMU et `virtiofsd`, pas les processus du build. Ce que cela prouve pour les cinq tâches n'est pas mesuré, et le doc 00 juge faible une trace « vide » seule.
- **Flux réseau du pod seulement.** Hubble les voit déjà (`builds/<pod>`, J7 de la 19b). Ce ne serait pas une trace Tetragon : le seuil, « Trace Tetragon `runtime-trace` signée », ne serait pas tenu à la lettre. L'export de Hubble est hors de `rejeu.sh` et son état dans le cluster n'est pas relu.

Rien de cela ne départage les options : ce que chaque point d'observation voit réellement n'est pas mesuré. La question est posée sans recommandation.

## Accords nommés que la suite demandera

Chaque étape fera l'objet d'une question à part :

- requêtes externes (relevés, lectures aux tags) ;
- verdict de Tetragon au doc 04 ;
- téléchargement des images et du chart de Tetragon ;
- installation dans le cluster (changement de configuration, pods sur les nœuds) ;
- pods de construction d'essai ;
- clé de signature et signature ;
- écriture dans le vrai Zot ;
- mise en service et entrée dans le rejeu.

## J1 : relevé à distance, en lecture seule (proposé au cadrage, fait le 03/12/2026)

Rien n'est installé ni exécuté depuis l'extérieur. Seuls des textes sont lus.

1. **Santé de Tetragon** (`cilium/tetragon`) : `tools/health/scorecard.sh` (`api.securityscorecards.dev` ; « n/d » attendu, d'après le doc 00) et `gh api` (releases, dernier commit, SECURITY.md, avis publiés, signatures des images et du chart). Auteurs et fusionneurs comptés, pas nommés.
2. **Kata**, dans la documentation de Tetragon à la dernière étiquette : ce qui est dit des runtimes à VM (Kata, gVisor).
3. **Prédicat `runtime-trace`** dans le dépôt `in-toto/attestation` : champs requis, version, statut, et producteur nommé s'il y en a un (sinon, le convertisseur est à nous : point 4).
4. **Noyau invité de Kata 4.3.1** (`kata-containers/kata-containers`, à l'étiquette `4.3.1`) : sa configuration active-t-elle eBPF et BTF ? Sans cela, un agent dans l'invité ne peut pas être jugé (point 2).

J1 ne mesure pas ce que Tetragon voit sous Kata : cela demande une installation, avec son accord. Hôtes : `api.securityscorecards.dev` et `api.github.com`. **`gh` sert les identifiants enregistrés du propriétaire** (trousseau) : les requêtes partent sous son compte GitHub, sans `GITHUB_TOKEN` dans l'environnement. Les points 1 à 8 restent ouverts ; ils se tranchent après J1, avec le propriétaire.

### Passage de J1 (« Lance J1 (Recommandé) », réponse du propriétaire à 2026-12-03T20:15:54Z)

Script [`j1-releve.sh`](j1-releve.sh), commité avant le passage (`4cf62fd6`). Passage d'un trait, de 20:16:45Z à 20:17:52Z, sous le compte GitHub du propriétaire ([prédictions et résultats](resultats/j1-predictions.md)). Les 8 prédictions : 7 tenues, P7 en partie.

- **Tetragon** : v1.8.0 du 30/10, 4 releases en un an ; Scorecard « n/d » ; SECURITY.md présent, 3 avis en un an ; 36 comptes humains en 90 jours (le plus actif à 15 %), 8 comptes de fusion ; archives de release avec sommes `.sha256sum`, sans signature ni provenance parmi les pièces (images non lues) ; licence Apache-2.0. **Sa documentation ne cite ni Kata ni gVisor.**
- **Prédicat `runtime-trace`** : v0.2 (0.2.0), sans champ `REQUIRED` *(corrigé par J8 : sept champs marqués `_required_`, en minuscules, que cette recherche ne voyait pas)*. La spécification ne nomme pas de producteur ; son exemple prend Tetragon comme moniteur. Elle note qu'un moniteur eBPF ne peut pas suspendre le build avant qu'un fichier soit utilisé. *Lecture de la session* : le convertisseur reste à écrire.
- **Noyau invité de Kata 4.3.1** (v6.18.56) : `CONFIG_BPF_SYSCALL=y` dans les fragments communs ; aucune ligne BTF dans les fragments `common/` et `x86_64/` (les autres dossiers ne sont pas lus). **Lecture locale hors liste (écart annoncé)** : la configuration du noyau posé par le PoC (`vmlinux-6.18.56-208`) n'a ni kprobes, ni ftrace, ni BTF ; le noyau `-debug` de la même archive les a. *Lecture de la session* : un agent dans l'invité demanderait au moins ce noyau.
- **Écart de périmètre** : signatures des images et du chart de Tetragon non lues (renvoyées à l'installation).

J1 ne ferme aucun des points 1 à 8. Le verdict de Tetragon au doc 04 attend le propriétaire.

## J2 : prérequis noyau de Tetragon (« Lance J2 (Recommandé) », réponse du propriétaire à 2026-12-03T20:50:44Z)

Prédictions écrites et commitées avant la question ; script [`j2-releve.sh`](j2-releve.sh) commité avant le passage (`c27eb165`). Passage d'un trait, de 20:51:18Z à 20:51:54Z, sous le compte GitHub du propriétaire, à l'étiquette v1.8.0 ([prédictions et résultats](resultats/j2-predictions.md)). Les 5 prédictions sont tenues, P5 sur les lignes lues.

- **Tetragon exige BTF** (FAQ, ligne 171), avec trois moyens de s'en passer : un fichier BTF externe, un fichier construit à partir des symboles de débogage, ou un noyau reconstruit. Noyau 4.19 au moins.
- **Options du bloc « List of required kernel configurations »** de la FAQ (lignes 107 à 128 ; seules les lignes qui citent un motif sont lues) : dont `CONFIG_BPF_EVENTS`, `CONFIG_FTRACE_SYSCALLS`, `CONFIG_DEBUG_INFO_BTF`, et `CONFIG_BPF_KPROBE_OVERRIDE` (ligne 128, son rattachement au bloc n'est pas lu). Ce n'est pas une porte tout-ou-rien : l'exemple de sortie de la FAQ montre `CONFIG_HAVE_BPF_JIT:n` (ligne 61), alors que l'option figure dans le bloc (ligne 119).
- **Fait lu** : BTF est exigé, et le noyau invité posé n'en a pas. *Lecture de la session* : il n'a pas non plus `CONFIG_FTRACE`, donc pas `CONFIG_FTRACE_SYSCALLS`. Seul `tetra probe` lancé dans l'invité trancherait, ce qui est une exécution, sur accord. Un fichier BTF externe ne comblerait que BTF. Le noyau `-debug` a BTF, kprobes, ftrace et `CONFIG_BPF_EVENTS` ; trois options requises n'y sont pas lues.
- **Écarts** : complément local tiré du cache du passage, sans requête (lignes des pages `installation/`) ; URL masquées après coup dans les deux journaux (adresse électronique et domaine personnel de tiers).

**Lecture locale hors liste, annoncée** (20:56:23Z, archive Kata du cache de la 08, sans réseau) : le binaire `-debug` est livré (non copié sur `sc-build`) et a BTF, `CONFIG_FTRACE_SYSCALLS`, `CONFIG_BPF_EVENTS`, kprobes et le JIT ; le noyau posé n'a ni BTF, ni ftrace, ni le JIT BPF. Les deux noyaux sont sans modules ni `CONFIG_BPF_KPROBE_OVERRIDE` ([résultats](resultats/j2-predictions.md#lecture-locale-hors-liste-annoncée-avant-dêtre-lancée-03122026-205623z)).

J2 ne mesure pas ce qu'un agent verrait dans l'invité. Les points 3 à 8 restent ouverts.

## J3 : avis de sécurité et vérification des images (« Lance J3 (Recommandé) », réponse du propriétaire à 2026-12-03T21:14:07Z)

Prédictions écrites et commitées avant la question ; script [`j3-releve.sh`](j3-releve.sh) commité avant le passage (`9eb21697`). Passage d'un trait, de 21:14:41Z à 21:15:18Z, sous le compte GitHub du propriétaire ([prédictions et résultats](resultats/j3-predictions.md)). Les 5 prédictions sont tenues : P3 en partie, P4 sur le motif cherché, P5 pour le SBOM seulement.

- **Avis** : 3 avis publiés, aucun ne touche la v1.8.0. Le plus grave, « high » (CVE-2026-65960), porte sur l'API gRPC d'administration sans authentification, joignable depuis les pods en `hostNetwork` ; il est corrigé en v1.7.0 (résumé seul lu, description et correctif non lus).
- **Images** : signées par cosign depuis la 0.8.4 (ligne 18), avec un SBOM signé sans clé par l'identité du workflow GitHub (ligne 63). Pour les images, « sans clé » n'est pas lu : les arguments de leur commande de vérification ne le sont pas. Aucune provenance, SLSA ni in-toto n'est citée.
- **Chart** : non lu au-delà du motif cherché (« helm » et une signature sur la même ligne) ; aucune ligne retenue n'en décrit la signature.

Rien n'est téléchargé ni vérifié. La vérification des signatures joindrait les registres et Sigstore : elle vient avec l'étape d'installation, sur accord. Les points 3 à 8 restent ouverts.

## Préparation de l'essai du point 2 (lectures du dépôt, sans réseau ni ssh)

Lectures faites le 03/12/2026 dans le dépôt seul, après J3. Rien n'est mesuré dans le cluster ni dans les VM. Question : comment mettre à l'essai « Processus dans l'invité », sans toucher les cinq tâches en service ?

| Lecture | Ce qu'elle dit | Source |
|---|---|---|
| Le nom `kata` est exigé à trois endroits | **Kyverno** : `pods-isolation` n'admet un conteneur privilégié ou une capacité ajoutée que si `runtimeClassName == 'kata'`, dans tous les espaces sauf `kube-system` et `kyverno` (d'après le commentaire du fichier ; configuration de Kyverno non relue). **Pod Security** : l'exemption ne vise que `runtimeClasses: [kata]` (fichier de la 08c, passé à kube-apiserver sur `sc-confiance` d'après son commentaire ; état du cluster non relu). **Porte** : `porte.construction_kata` refuse un TaskRun de construction dont la spec signée ne porte pas `runtimeClassName` `kata` | [`admission.yaml`](../08-trust-plane/politique/admission.yaml), lignes 2 et 67 à 105 ; [`admission.yaml` de la 08c](../08c-durcissement/config/admission.yaml), ligne 21 ; [`porte.rego`](../08-trust-plane/politique/porte/porte.rego), lignes 46 à 52 |
| Un second handler est possible dans containerd | Le handler `kata` est une section du fichier d'appoint `config-v3.toml.d/kata.toml`, avec son propre `ConfigPath`. Une seconde section, dans un autre fichier d'appoint, pourrait pointer une autre configuration du shim. Poser ou retirer un fichier d'appoint demande un redémarrage de `$D_AGENT` sur `sc-build`, rattrapage suspendu, comme `kata.sh installer`. C'est `rke2-agent` sous `DISTRO=rke2` : la dernière installation (01/12/2026, 15:16:19Z) a posé le fichier d'appoint sous `/var/lib/rancher/rke2` ; état non relu depuis | [`containerd-kata.toml`](../08-trust-plane/kata/containerd-kata.toml) ; [`kata.sh`](../08-trust-plane/kata.sh), lignes 60 et 217 à 259 ; [`distro.sh`](../08-trust-plane/distro.sh), lignes 22 à 25 ; [`kata-installer.log`](../08-trust-plane/resultats/kata-installer.log), lignes 1 et 8 |
| `/opt/kata` est contrôlé « sans rien en trop » | `conforme_vm` exige que `/opt/kata` de `sc-build` soit égal au manifeste, sans fichier ni lien en trop. Seule l'étape `installer` l'appelle, et le rejeu passe par elle. Un noyau `-debug` ou une configuration d'essai posés sous `/opt/kata` la feraient échouer tant qu'ils y sont. `installer` exige aussi que le handler `kata` pointe `ConfigPath == $SHIM_CONF` ; la configuration du shim est dans le manifeste, avec son sha256, et le lien `vmlinux.container` est comparé au manifeste. **Basculer le noyau du handler `kata`, par l'une ou l'autre voie, ferait échouer `installer` tant que c'est en place.** `temoin`, lancé après chaque redémarrage des VM, ne passe pas par `conforme_vm` : il vérifie que le runtime `kata` est chargé et qu'un pod sous `kata` rend un noyau `6.18.56*` | [`kata.sh`](../08-trust-plane/kata.sh), lignes 190 à 194, 253 à 255 et 469 à 478 ; [`redemarrer.sh`](../08-trust-plane/redemarrer.sh), ligne 169 ; [`rejeu.sh`](../08-trust-plane/rejeu.sh), ligne 176 |
| Un conteneur ajouté aux tâches | Les tâches de construction sont des bundles signés, et la règle `tekton-references` borne le `podTemplate` (ni volume, ni `hostNetwork`). *Lecture de la session, documentation de Tekton non relue* : un `podTemplate` n'ajoute pas de conteneur ; un agent à côté du build serait un `sidecar` de la tâche, donc une tâche modifiée et re-signée, pour chacune des cinq | [`admission.yaml`](../08-trust-plane/politique/admission.yaml), lignes 5 à 7 et 59 à 63 |
| Pod de mesure restreint sous Kata | **Précédent en service** : `temoin` crée dans `builds` un pod conforme à `restricted` (uid 65532, aucune capacité, seccomp `RuntimeDefault`), sous `kata`, avec des limites (`LIMITES_MESURE`, règle des limites obligatoires de la 08c). Les règles `zone-build` (nodeSelector `zone=build`, aucun jeton de compte de service) et `pods-isolation` l'admettent. Les règles de la 08c ne sont pas relues en entier | [`kata.sh`](../08-trust-plane/kata.sh), lignes 266 à 278 et 469 à 478 ; [`admission.yaml`](../08-trust-plane/politique/admission.yaml), lignes 139 à 170 |
| Autres configurations du shim livrées par l'archive | **Non lu** | — |

*Lectures de la session, non mesurées* :

- **Un handler d'essai ne vaut que pour l'essai.** En service, la porte exige `kata` dans la spec signée. Passer les cinq tâches sous le `-debug` voudrait donc dire changer le noyau du handler `kata` lui-même, ou toucher la porte, qui reste hors de cette brique. Aucun build n'est mesuré sous le `-debug`.
- **L'essai se coupe en deux.** Un pod non privilégié, bâti comme celui de `temoin` mais sous une RuntimeClass d'essai, n'est refusé par aucune des règles lues de `admission.yaml` (les règles de la 08c ne sont pas relues en entier). **`uname -r` ne départage pas les deux noyaux** : le noyau posé rend « 6.18.56 », et ce que rend le `-debug` n'est pas lu. Le témoin serait la présence de `/sys/kernel/btf/vmlinux`, avec un contrôle : le même pod sous `kata` (absence attendue) et sous le handler d'essai (présence attendue). Tetragon, lui, demande un conteneur privilégié dans l'invité. Sous un autre nom que `kata`, ce conteneur serait refusé par `pods-isolation` et par Pod Security. Il faudrait alors deux changements de politique, dont un redémarrage de kube-apiserver sur `sc-confiance`, ou bien basculer le noyau du handler `kata` le temps de l'essai, sans aucun build pendant ce temps ; `installer` échouerait alors tant que la bascule est en place.
- **Fichiers d'essai hors de `/opt/kata`.** Un noyau et une configuration d'essai posés ailleurs laisseraient `conforme_vm` vrai. Que le shim accepte un noyau hors de `/opt/kata` n'est pas lu.
- **Place de l'agent en service** : un conteneur ajouté imposerait la re-signature des cinq tâches. Une image invitée refaite sortirait de la méthode « archive attestée » et du manifeste. Dans les deux cas, l'agent tournerait sous le même root que le build (point 4). Cette décision vient après l'essai : elle dépend de ce qu'il montrera.

**Coût, face aux 1,5 pw estimées (3 pw pour la règle des 2×)** : l'effort relevé jusqu'à J3 est de 1 h 10 min 34 s (de 20:08:18Z à 21:18:52Z au [chrono](resultats/chrono.tsv)). La session ne chiffre pas la suite en heures ; elle compte les accords de chaque option dans la question.

**Choix du propriétaire : « Essai complet »**, verbatim, réponse à 2026-12-03T21:58:22Z (heure du message dans le journal de la session, tronquée à la seconde), question posée sans recommandation. Options : essai du noyau seul, essai complet, revenir sur le point 2. Ce choix ne vaut que la préparation à sec. Il ne vaut ni copie sur `sc-build`, ni ssh, ni redémarrage, ni RuntimeClass, ni pod, ni téléchargement, ni changement de politique : chacun reste un accord nommé, après des prédictions commitées. **La voie reste à choisir** : deux changements de politique (`pods-isolation` et exemption Pod Security, avec deux redémarrages de kube-apiserver, pose et retrait), ou la bascule du noyau du handler `kata` le temps de l'essai, sans aucun build.

## Préparation de la voie de l'essai complet (lectures du dépôt, sans réseau ni ssh)

Lectures faites le 03/12/2026 dans le dépôt seul, après le choix « Essai complet ». Rien n'est mesuré dans le cluster ni dans les VM.

| Lecture | Ce qu'elle dit | Source |
|---|---|---|
| Builds lancés hors du CronJob | `suspendre_rattrapage` ne suspend que le CronJob `rattrapage` et vérifie qu'aucun PipelineRun n'est actif **au moment de l'appel**. L'EventListener `el-forgejo` (espace `declencheurs`) crée aussi des PipelineRuns dans `builds`, sur un webhook de Forgejo : il n'est pas arrêté | [`kata.sh`](../08-trust-plane/kata.sh), lignes 201 à 215 ; [`declencheurs.yaml`](../08-trust-plane/politique/declencheurs.yaml), lignes 1 à 4 |
| Origine des images | La règle `images-zot-par-digest` de la 08c n'admet que des images de `sc-stockage.poc.test:5000/`, par digest, dans tous les espaces sauf les espaces système. Le rejeu la passe en `Deny` (`h5_deny`) ; état en service non relu. **L'image de Tetragon devrait donc être copiée dans le vrai Zot**, dans les deux voies : écriture sur accord nommé. La règle `limites-obligatoires` impose des limites de CPU et de mémoire au pod d'essai, comme au pod de `temoin` | [`durcissement.yaml`](../08c-durcissement/politiques/kyverno/durcissement.yaml), lignes 7 à 28 et 33 à 57 ; [`rejeu.sh`](../08-trust-plane/rejeu.sh), ligne 267 |
| Contrôles touchés par la voie « politiques » | Aucun contrôle lu ne compare au dépôt les règles Kyverno en service, ni le contenu du fichier d'admission de kube-apiserver : `etape_h1_controle` de la 08c lit ses arguments, et `sonde_kyverno` sonde la règle `zone-confiance`. Seul `psa_en_place` (`kata.sh exemption`) compare le fichier au dépôt, mais aux fichiers de la 08b, que la 08c a remplacés ; ce qu'il rend aujourd'hui n'est pas relu. La pose de l'exemption suit `etape_h1_api` de la 08c : copie, redémarrage de `rke2-server` sur `sc-confiance`, attente d'un nouveau kube-apiserver, rattrapage suspendu | [`kata.sh`](../08-trust-plane/kata.sh), lignes 312 et 386 à 390 ; [`durcissement.sh`](../08c-durcissement/durcissement.sh), lignes 181 à 209 et 226 à 227 ; [`commun.sh`](../08-trust-plane/commun.sh), lignes 267 à 273 |
| Noyau hors de `/opt/kata` | Aucune ligne `valid_` dans le relevé de la configuration du shim. **Non lu** | [`kata-verifier.log`](../08-trust-plane/resultats/kata-verifier.log) |

*Lectures de la session, non mesurées* :

- **Voie « politiques »** (handler et RuntimeClass d'essai). Les cinq tâches restent sous le noyau posé, et des builds peuvent tourner pendant l'essai. L'étape du noyau passe d'abord par le handler d'essai, sans toucher aux politiques : on peut s'arrêter là si BTF n'apparaît pas. Ensuite, `pods-isolation` et l'exemption Pod Security sont changées, puis remises : deux poses, deux retraits, dont deux redémarrages de `rke2-server`. Tant que c'est en place, les règles en service diffèrent du dépôt, et aucun contrôle lu ne le relève. Si le shim refuse un noyau hors de `/opt/kata`, `installer` échoue aussi pendant l'essai.
- **Voie « bascule »** (noyau du handler `kata` changé le temps de l'essai). Elle n'a besoin ni de handler ni de RuntimeClass d'essai, ni de changement de politique. Le contrôle BTF devient un avant et un après, sous `kata`. Elle sort du cadre « sans toucher les cinq tâches en service » : le handler des cinq tâches est touché dès la première étape. `installer` échoue tant que la bascule est en place. **Risque propre** : un build lancé par `el-forgejo` pendant la fenêtre tournerait sous le `-debug`, avec `runtimeClassName` `kata` dans la spec signée ; la porte ne le verrait pas. L'empêcher demanderait d'arrêter aussi l'EventListener, un changement de plus, non lu.
- **Commun aux deux voies** : téléchargement de l'image de Tetragon et vérification de ses signatures (registres, Sigstore), copie dans le vrai Zot, pod privilégié avec limites. L'origine de l'image fera une question à part.

*Retouche* : le commit d'inscription du choix (`f5dc4daf`) écrivait « un redémarrage de kube-apiserver » pour la voie « politiques ». Pose et retrait comptés, ce sont deux ; le paragraphe du choix est corrigé.

*Additif du 03/12/2026* : la question de la voie a d'abord été posée sans recommandation. Le propriétaire a répondu par une question, « que recommande l'advisor ? » (2026-12-03T22:07:38Z, heure du message dans le journal de la session, tronquée à la seconde). **Recommandation du conseiller, donnée à cette demande : la voie « politiques ».** Elle s'appuie sur des lectures du dépôt, pas sur des mesures. Elle offre un point d'arrêt après le noyau, sans politique ni handler des cinq tâches touchés. La bascule touche la chaîne de preuve : un build d'`el-forgejo` serait signé `kata` sous un autre noyau, sans que la porte le voie. Les poses de la voie « politiques » ont un précédent (`etape_h1_api` de la 08c). Limites : plus d'accords, dont deux redémarrages de `rke2-server` en zone de confiance ; aucun contrôle lu ne relève l'écart des règles pendant l'essai, donc le retrait et le contrôle du retour à l'état versionné iront dans les prédictions et le script ; noyau hors de `/opt/kata` non lu ; état du cluster non relu. Aucune décision n'est inscrite.

**Choix du propriétaire : « Voie politiques »**, verbatim, réponse à 2026-12-03T22:17:08Z (heure du message dans le journal de la session, tronquée à la seconde), à la question reposée avec la recommandation du conseiller (« Voie politiques (Recommandé) »). Ce choix ne vaut que la préparation à sec : chaque étape (copie sur `sc-build`, fichier d'appoint et redémarrage de `rke2-agent`, RuntimeClass, pods, téléchargement, écriture dans le vrai Zot, changements de politique et redémarrages de `rke2-server`) reste un accord nommé, après des prédictions commitées. Première étape : le noyau d'essai sous le handler d'essai, sans politique touchée.

## J4 : noyau d'essai sous un handler d'essai (« Lance J4 (Recommandé) », réponse du propriétaire à 2026-12-03T22:21:50Z)

Prédictions P1 à P9 écrites et commitées avant la question, retouchées après relecture du conseiller avant la question ([prédictions](resultats/j4-predictions.md)). Script [`j4-noyau.sh`](j4-noyau.sh), fichier d'appoint [`kata-essai.toml`](essai/kata-essai.toml) et RuntimeClass [`runtimeclass-essai.yaml`](essai/runtimeclass-essai.yaml) écrits après l'accord, commités avant le passage. Passage d'un trait de 22:25:04Z à 22:29:13Z, quatre étapes au code 0 ([résultats](resultats/j4-predictions.md)). Huit prédictions tenues, P8 non tranchée.

- **Le noyau `-debug` démarre sous Kata et expose BTF** : sous `kata-essai`, `/sys/kernel/btf/vmlinux` est présent (5532558 octets), et QEMU charge `/var/lib/kata-essai/vmlinux-6.18.56-208-debug`. Sous `kata`, BTF est absent et QEMU charge le noyau de `/opt/kata`. `uname -r` rend `6.18.56` dans les deux cas.
- **Handler des cinq tâches inchangé** : section `kata` identique avant, pendant et après, `/opt/kata` conforme au manifeste tout du long. Containerd de `sc-build` a toutefois redémarré deux fois (`rke2-agent`, 23 s et 22 s jusqu'à `Ready`), sans PipelineRun actif ni créé pendant le passage.
- **Retrait complet** : handler et RuntimeClass d'essai absents, dossier d'essai effacé, pod de contrôle sous `kata` sans BTF.
- **Loki non lu** : Grafana était injoignable depuis l'hôte. Le script n'a pas compté cet échec, d'où un code 0. **Le nœud `sc-stockage` (Zot, Grafana, Loki) est `Ready=Unknown` depuis le 02/12/2026 à 07:11:39Z** (dernier signal à 07:05:59Z ; lecture `kubectl` hors liste, après le passage). Cause non établie, aucun ssh. Les pods de J4 ont pris l'image déjà présente sur `sc-build`. La règle « tout consultable dans Grafana » n'est pas tenue pour J4, et la suite de la voie (image de Tetragon dans le vrai Zot) passe par ce nœud.

La suite de la voie « politiques » (Tetragon dans un pod privilégié, image dans le vrai Zot, `pods-isolation` et exemption Pod Security) reste à préparer, chaque étape sur accord nommé.

## Préparation de l'étape Tetragon (lectures du dépôt, sans réseau ni ssh)

Lectures faites le 03/12/2026 dans le dépôt seul, après J4, sur « continue ». Rien n'est mesuré dans le cluster ni dans les VM. La seule lecture du cluster est `kubectl get nodes` (23:15:19Z) : les trois nœuds sont `Ready`, `sc-stockage` en `6.12.118+deb13-amd64`, `sc-build` et `sc-confiance` en `6.12.113+deb13-amd64`.

| Lecture | Ce qu'elle dit | Source |
|---|---|---|
| Pod Security exempte `kube-system` | L'exemption vise `runtimeClasses: [kata]` **et** `namespaces: [kube-system]`. État de kube-apiserver non relu | [`admission.yaml` de la 08c](../08c-durcissement/config/admission.yaml), lignes 19 à 22 |
| Kyverno exclut `kube-system` | Les règles de la 08 sont écrites pour des espaces système exclus par la configuration de Kyverno (`kube-system`, `kyverno`), d'après le commentaire ; configuration de Kyverno non relue. `zone-build` ne vise que `builds`. Les règles de la 08c (`limites-obligatoires`, `images-zot-par-digest`) excluent `kube-system` par leur propre `namespaceSelector` | [`admission.yaml`](../08-trust-plane/politique/admission.yaml), lignes 2 et 142 à 170 ; [`durcissement.yaml`](../08c-durcissement/politiques/kyverno/durcissement.yaml), lignes 13 à 18 et 39 à 44 |
| Origine des images des nœuds | `registries.yaml` ne déclare que la CA du PoC pour Zot, sans miroir. Les images système de RKE2, de Cilium et de local-path sont déposées en archives dans `agent/images` à l'installation. La sortie des nœuds vers un registre public n'est pas lue | [`registries.yaml`](../08-trust-plane/stockage/registries.yaml) ; [`rke2.sh`](../08b-rke2/rke2.sh), lignes 118 à 120 |
| Comptes qui créent des pods dans `kube-system` | Les preuves comptent les **comptes de service** qui peuvent créer des pods dans `kube-system` (6 sous RKE2). Un pod créé par l'administrateur ne change pas ce compte | [`distro.sh`](../08-trust-plane/distro.sh), ligne 32 ; [`preuves.sh`](../08-trust-plane/preuves.sh), lignes 2406 et 2640 |
| Politiques Cilium et `kube-system` | Les politiques lues ne citent `kube-system` que comme destination (DNS) ; aucune ne vise ses pods en sortie. Le dossier n'est pas relu en entier | [`espaces-sans-politique.yaml`](../08c-durcissement/politiques/cilium/espaces-sans-politique.yaml), ligne 27 ; [`hote-commun.yaml`](../08c-durcissement/politiques/cilium/hote-commun.yaml), ligne 35 |

*Lectures de la session, non mesurées* :

- **Tetragon doit être dans le même pod que ce qu'il observe.** Sous Kata, chaque pod a sa propre VM. Un pod Tetragon à part ne verrait que sa VM, pas celle d'un build. L'essai mettrait donc dans un même pod un conteneur Tetragon privilégié et un conteneur témoin, qui lance des processus et ouvre une connexion. En service, ce serait un `sidecar` des cinq tâches, sous `kata`. *Retouche après relecture du conseiller (avant la question)* : `pods-isolation` n'admet sous `kata` que `privileged` et les capacités ajoutées. `hostNetwork`, `hostPID`, `hostIPC` et `hostPath` y sont refusés **même sous `kata`** (lignes 96 à 99). Le déploiement habituel de Tetragon monte des chemins de l'hôte et tourne en `hostNetwork`, d'après la mémoire du conseiller ; le chart v1.8.0 n'est pas lu. **La forme admissible en service serait donc un Tetragon sans aucun champ `host*`**, et c'est cette forme que l'essai doit mesurer. Les changements de politique de la voie « politiques » ne servent qu'à l'essai, parce que son handler ne s'appelle pas `kata`.
- **L'inconnue qui décide de la faisabilité est la même dans les deux voies.** Tetragon, sans l'espace PID racine de l'invité, relie-t-il ses événements aux processus du conteneur voisin ? Ce n'est pas lu dans sa documentation. La branche d'échec serait `shareProcessNamespace` : aucune règle du dépôt ne le cite (`git grep` : 0 ligne sous `poc/bricks`), et Pod Security `restricted` ne le limite pas, d'après la session (non relu). Le critère serait l'exécution du témoin, binaire et arguments compris, et sa connexion (cible interne ou boucle locale), pas un événement quelconque.
- **Variante `kube-system`** : le pod d'essai, sous `kata-essai`, serait créé dans `kube-system`. Pod Security et Kyverno l'admettraient sans changement de politique ni redémarrage de `rke2-server`, et la règle des images ne s'y applique pas. Il garde ce qui est mesuré (Tetragon dans l'invité, sous le `-debug`) et retire deux poses, deux retraits et deux redémarrages en zone de confiance. **Ce qu'elle coûte** : un pod privilégié d'un espace système sur le nœud hostile (dans la VM de Kata, sans jeton de compte de service, `automountServiceAccountToken: false`) ; aucune règle de `builds` (Cilium `builds-sans-internet`, `zone-build`) ne s'applique au témoin ; ce n'est plus la voie choisie à 22:17:08Z, d'où la question. **Elle ne vaut que sous deux conditions** (conseiller) : `kube-system` retire justement le garde-fou qui verrait un champ `host*`, donc le pod d'essai doit porter toutes les contraintes de `builds` (aucun champ `host*`, aucun jeton, des limites, `zone=build`) ; et son jumeau dans `builds` doit être jugé en dry-run serveur (`politique.sh admission`) avant tout passage : admis sous `kata`, refusé sous `kata-essai` par les seuls messages « hors Kata ». L'exclusion de `kube-system` par Kyverno n'est lue que dans un commentaire : le dry-run serveur du pod dans `kube-system` irait aussi dans l'étape `avant`, avec la recherche des contrôles et des alertes qui listent les pods de `kube-system`.
- **Commun aux deux** : reposer le handler et la RuntimeClass `kata-essai` (deux redémarrages de `rke2-agent`, comme J4), télécharger l'image de Tetragon et vérifier sa signature (requête externe), puis la mettre à portée de `sc-build`. Dans `builds`, seule une image du vrai Zot passe la règle des images (en `Deny` après le rejeu). Dans `kube-system`, une archive déposée sur `sc-build` suffirait aussi. L'origine de l'image fera une question à part, après celle-ci. Si l'image arrive par archive, son retrait de `sc-build` ira dans le script.

**Écart** : la lecture `kubectl get nodes` (23:15:19Z) n'était pas annoncée.

**Choix du propriétaire : « Variante kube-system (Recommandé) »**, verbatim, réponse à 2026-12-03T23:25:09Z (heure du message dans le journal de la session, tronquée à la seconde). La question portait la recommandation du conseiller. Ce choix ne vaut que la préparation à sec : reposer `kata-essai`, télécharger et vérifier l'image, la mettre à portée de `sc-build`, créer le pod restent des accords nommés, après des prédictions commitées. La voie « politiques » n'est pas jouée : `pods-isolation` et l'exemption Pod Security restent intouchées.

### Origine de l'image de Tetragon (lectures du dépôt, sans réseau ni ssh)

Lectures faites le 03/12/2026, après le choix de la variante. **Le nom exact de l'image et les arguments de sa vérification ne sont pas lus** : J3 n'a retenu de `verify.md` que les lignes qui citent un motif (lignes 18, 23 et 63 ; l'URL de l'image et la suite de la commande, lignes 24 à 29, ne le sont pas). Les lire, puis télécharger l'image et vérifier sa signature, sont des requêtes externes, à demander à part ([journal de J3](resultats/j3-docs.log), lignes 5 à 15).

| Voie | Ce qu'elle demande | Lu dans le dépôt |
|---|---|---|
| Copie dans le vrai Zot | Écriture dans le vrai Zot (accord nommé), dans un dépôt d'essai, par digest. Le pod tire l'image comme les autres pods de `sc-build`. Son jumeau dans `builds` passe aussi la règle des images. L'écriture est journalisée dans Loki, donc consultable dans Grafana. **Pas de retrait possible** : Zot est configuré sans suppression (refus attendu et mesuré par la 08), et sa rétention garde tout hors `vulndb/grype` et `builds/scan/**` ; l'image resterait jusqu'au prochain rejeu de zéro. Le relevé de Zot des KPI (20) liste chaque dépôt hors `builds/` sur une ligne `HORS` | Précédent : `oras cp` vers le vrai Zot dans la 03 ([`prefetch.sh`](../03-deps-closure/prefetch.sh), lignes 116 et 152) ; CA seule dans [`registries.yaml`](../08-trust-plane/stockage/registries.yaml) ; [`stockage.sh`](../08-trust-plane/stockage.sh), lignes 8, 15 et 173 à 184 ; [`zot.json`](../08-trust-plane/stockage/zot.json), lignes 9 à 42 ; [`releve-zot.sh`](../20-kpi/releve-zot.sh), lignes 48 à 53 |
| Archive importée sur `sc-build` | ssh et sudo dans la VM (changement de configuration, accord nommé), import dans containerd, retrait après l'essai. Rien n'est écrit dans Zot. Ce qui en reste dans Grafana n'est pas lu (journal de la VM) | Précédent : images système déposées en archives à l'installation ([`rke2.sh`](../08b-rke2/rke2.sh), lignes 118 à 120) |
| Tirage direct par le nœud | Le nœud hostile joint le registre public. Possible seulement dans `kube-system`, puisque la règle des images n'y vaut pas. Aucune trace dans Zot | `hote-commun` ne porte que des règles d'entrée : aucune règle de sortie de l'hôte n'est lue. Les trois VM ont joint les dépôts Debian le 02/12 (mise à jour automatique, [journal](resultats/vm-mises-a-jour.log)). La sortie vers un registre public n'est pas mesurée ; aucun miroir dans `registries.yaml` |

*Lecture de la session, non mesurée* : `sc-stockage`, qui porte Zot, a été injoignable environ 40 h (cause non établie). *Retouche après relecture du conseiller* : la voie Zot n'en dépend qu'à la copie et au premier tirage ; les pods de J4 ont tourné sur l'image déjà en cache pendant la coupure. En service, le `sidecar` dans `builds` exigera de toute façon une image du vrai Zot.

*Retouche du critère du jumeau (conseiller, après le commit `fea96478`)* : sous `kata-essai` dans `builds`, Pod Security refuserait aussi, et la 08c a relevé des motifs de refus instables ([README de la 08c](../08c-durcissement/README.md), ligne 677). « Refusé par les seuls messages hors Kata » n'est donc pas un critère sûr. Le témoin qui porte est le jumeau **sous `kata`, admis** en dry-run serveur, avec une référence d'image à la forme de Zot par digest, pour que la règle des images ne masque pas un refus `host*`. Cet écart avec le vrai pod (image d'une autre origine) sera déclaré.

**Choix du propriétaire : « Archive sur sc-build (Recommandé) »**, verbatim, réponse à 2026-12-03T23:50:02Z (heure du message dans le journal de la session, tronquée à la seconde), à la question qui portait la recommandation du conseiller. L'image sera importée dans containerd de `sc-build`, dans la même fenêtre que la repose de `kata-essai`, puis retirée avec un contrôle « 0 attendu ». Rien ne sera écrit dans Zot. Ce choix ne vaut que la préparation à sec : la lecture de `verify.md`, le téléchargement, la vérification par cosign, le ssh, le sudo et l'import restent des accords nommés, après des prédictions commitées.

## J5 : nom de l'image, vérification et montages de Tetragon (« Lance J5 (Recommandé) », réponse du propriétaire à 2026-12-03T23:57:29Z)

Prédictions écrites et commitées avant la question, avec un additif après relecture du conseiller ; script [`j5-releve.sh`](j5-releve.sh) commité avant le passage (`bdfc1ff6`). Passage de 23:58:24Z à 23:59:22Z, sous le compte GitHub du propriétaire, puis second passage de l'étape `manifeste` seule, en anonyme sur `quay.io`, le 04/12 de 00:00:11Z à 00:00:13Z ([prédictions et résultats](resultats/j5-predictions.md)). Six prédictions tenues (P3, P5 à P9), deux en partie (P4, P10), une non tenue (P2), P1 non tenue sur `verify.md` et tenue sur le chart.

- **Image** : `quay.io/cilium/tetragon:v1.8.0`, index OCI `sha256:5ed9088a…`, variante amd64 `sha256:ecd2dc7d…`, 13 couches, **97 657 124 octets compressés**. Le chart la nomme par étiquette, sans digest.
- **Vérification** : identité exacte du workflow de release (`build-images-releases.yml@refs/tags/<release tag>`), émetteur OIDC de GitHub Actions, donc sans clé : elle joindra Sigstore.
- **Forme du chart** : `hostNetwork: true`, montages `hostPath` (`/proc` de l'hôte sur `/procRoot`, `/sys/fs/bpf`, `/var/run/cilium`, `/var/run/tetragon`), pas de `hostPID`, agent **non privilégié** par défaut avec une capacité, et un conteneur d'initialisation privilégié qui monte bpffs. Aucune de ces formes n'est admissible sous `kata` en service (champs `host*`). L'agent a `--procfs` (défaut `/proc/`), `--btf`, `--enable-k8s-api` et `--enable-cri` ; leurs valeurs par défaut, sauf `--procfs`, ne sont pas lues.
- **Écarts** : garde de `manifeste` remplacée après le premier passage (commitée avant le second) ; texte des lignes Go perdu à l'affichage, repris du cache sans requête.

Rien n'est téléchargé ni vérifié. La question suivante portera sur le téléchargement de l'image et sa vérification par cosign.

## J6 : vérification et téléchargement de l'image de Tetragon (« j6 mais on peut compact avant ? », message du propriétaire à 2026-12-04T00:06:06Z)

Prédictions écrites et commitées avant la question ; script [`j6-releve.sh`](j6-releve.sh) écrit après l'accord et commité avant le passage (`cf4d8d33`). Passage le 04/12 de 08:18:44Z à 08:18:56Z, code 0 ([prédictions et résultats](resultats/j6-predictions.md), [journal](resultats/j6-releve.log)). **Cinq prédictions tenues (Q3 au sens lu), Q6 tenue en Mo décimaux seulement** : l'archive fait 97,7 Mo décimaux mais 93,2 Mio, et la prédiction ne fixait pas l'unité.

- **Vérification avant tout tirage** : l'index `sha256:5ed9088a…`, relu dans l'en-tête du registre, est vérifié par cosign **par digest**, avec l'identité exacte du workflow de release au tag `v1.8.0` et l'émetteur de GitHub Actions. Une signature est trouvée, et son digest signé est celui de l'index.
- **Chaîne jusqu'au pod** : l'index relu a le sha256 attendu et cite la variante amd64 `ecd2dc7d…`. Cette variante n'a pas de signature lisible par cosign 3.1.4 (« no signatures found »), ce qui ne prouve pas qu'elle n'en a aucune. Elle tient sa confiance de l'index signé qui la cite.
- **Téléchargement** : 15 blobs, chacun de sha256 égal à son nom ; 13 couches, 97 657 124 octets, comme J5.
- **Archive** : `~/.cache/supply-chain-poc/17/j6/tetragon-amd64.tar`, tar aux options de reproductibilité, 97 679 360 octets, sha256 `bf5fbd96…`, nommée par étiquette et par digest comme les archives de la 08b. Le pod d'essai citera `quay.io/cilium/tetragon@sha256:ecd2dc7d…` avec `imagePullPolicy: Never`.
- **Ce qui n'est pas fait** : ni ssh, ni import, ni pod ; reproductibilité de l'archive non mesurée ; liste des contrôles de cosign (journal de transparence, chaîne du certificat) non archivée, seuls le code 0 et les champs de la signature le sont. L'étape suivante (repose du handler `kata-essai`, import de l'archive sur `sc-build`, pod d'essai dans `kube-system`) demande sa propre question.

## J7 préparé : Tetragon dans l'invité Kata (lectures locales, sans réseau ni ssh)

Prédictions R1 à R12 écrites le 04/12 et commitées avant la question ([prédictions](resultats/j7-predictions.md)). Lectures locales annoncées : l'archive de J6 (configuration, fichiers des couches, noms d'options par `strings`, rien exécuté, extraction effacée) et la configuration du noyau `-debug` relevée à J2 (kprobes et tracepoints présents). Un pod de trois conteneurs dans `kube-system`, sous `kata-essai` : Tetragon privilégié, sans aucun champ `host*`, image importée par `ctr` et citée par digest ; un témoin qui exécute un marqueur bâti à l'exécution et tente une connexion sur la boucle locale ; un lecteur qui recopie les événements sur sa sortie, donc dans Loki. Deux pods, sans puis avec `shareProcessNamespace`. Trois niveaux jugés à part : l'agent démarre, l'exécution est vue, la connexion est vue ; le rattachement (PID, parent, pod) est relevé à part. Rien n'est lancé avant l'accord nommé.

**Écart sur J6** : `shellcheck` a tourné sur `j6-releve.sh` avant son commit sans être annoncé (déclaré dans les [résultats de J6](resultats/j6-predictions.md)).

## J7 : Tetragon dans l'invité Kata (« Lance J7 (Recommandé) », réponse du propriétaire à 2026-12-04T09:11:25Z)

Script [`j7-tetragon.sh`](j7-tetragon.sh) commité avant le passage (`54964642`). Passage de 09:15:18Z à 09:22:59Z ; complément du retrait ([`j7-retrait-complement.sh`](j7-retrait-complement.sh), `90f3b27e`) à 09:23:57Z ([prédictions et résultats](resultats/j7-predictions.md)). Sur treize prédictions : huit tenues (R3 à R6, R8, R9, R10b, R12), trois en partie (R1, R2, R7), une non tenue (R10), une tenue après le complément (R11).

- **Les trois niveaux sont tenus, dans les deux pods** : Tetragon v1.8.0 démarre dans la VM de Kata sous le noyau `-debug`, privilégié, **sans aucun champ `host*`**, image importée et citée par digest ; il voit les **12 exécutions du marqueur sur 12** (binaire et arguments égaux) et, après le chargement d'une politique `tcp_connect`, les **12 connexions sur 12**. Il voit toute la VM, `kata-agent` compris.
- **Rattachement** : pas de champ de pod (sans l'API), un identifiant de conteneur présent, mais **le parent rapporté est faux quand il est né avant Tetragon** (`/usr/bin/tetragon` sans partage, `/pause` avec, pour les douze marqueurs) ; il est juste pour un parent né après (additif). `shareProcessNamespace` ne change rien d'autre.
- **API gRPC de Tetragon ouverte en TCP sans TLS** (avertissement de l'agent) : dans un pod de build, le build partagerait le réseau du pod. Avec un agent dans la VM où le build est root, cela tend contre « signée hors du build ».
- **Grafana** : les événements, recopiés sur la sortie d'un conteneur, sont comptés dans Loki (168 lignes par pod). Les journaux de `kube-system` sont collectés : P8 de J4 est tranchée pour cet espace.
- **Retrait** : complet après un complément. L'import avait ajouté un troisième nom (`sha256:<configuration>`), que le script ne retirait pas. containerd de `sc-build` est revenu à 79 noms, 221 contenus et 341 instantanés, comme avant l'import ; handler, RuntimeClass et dossier d'essai retirés, `/opt/kata` conforme.
- **Écarts** : retrait incomplet au premier passage ; `$$` réduit à `$` par Kubernetes dans la commande du témoin (PID du témoin non écrit, marqueur toujours bâti à l'exécution).
- **Ce qui reste avant le seuil** (« Trace Tetragon `runtime-trace` signée ») : la forme en service (noyau `-debug` pour le handler `kata` des cinq tâches, Tetragon dans chaque pod de build, image dans Zot), le parent faux, et la signature de la trace. Rien de cela n'est mesuré ; la suite demande une décision.

## Voies vers le seuil (préparation à sec, lectures du dépôt, sans réseau ni ssh)

Lectures faites le 04/12/2026 dans le dépôt seul, après J7, sur « continue ». Rien n'est mesuré ni lancé. Aucune question n'est posée dans ce tour : elle viendra au tour suivant, avec la recommandation du conseiller.

### Ce qu'aucune voie ne lève : l'agent tourne dans la VM du build

Les cinq tâches de construction tournent en root privilégié dans la VM de Kata, sans seccomp ([ADR 0001](../../../docs/adr/0001-runtime-isolation.md), décision définitive). J7 a mesuré que Tetragon voit ce qui se passe dans la VM depuis un conteneur privilégié de la même VM. Il a aussi relevé que son API gRPC écoute en TCP sans TLS : son propre avertissement dit que tout utilisateur qui a un accès réseau peut modifier sa configuration ([résultats de J7](resultats/j7-predictions.md), ligne 126). Dans un pod de build, le build partagerait ce réseau. Le relevé des options de J5, partiel, ne cite aucune option qui déplacerait ou fermerait cette API ([`j5-options.log`](resultats/j5-options.log)).

*Recoupement* : J3 a lu un avis « high » sur cette même API (CVE-2026-65960), corrigé en v1.7.0 d'après son seul résumé ; J7 relève pourtant l'écoute en TCP sans TLS en v1.8.0. Ce que corrige le correctif n'est pas lu (ligne 125 plus haut).

*Lecture de la session, non mesurée* : un build root et privilégié dans la même VM pourrait aussi aveugler l'agent, par exemple en détachant ses programmes eBPF. Il pourrait même falsifier la trace : à J7, l'export passait par un fichier et par la sortie d'un conteneur de la même VM. Le convertisseur ne devrait lire que le flux du conteneur de l'agent, ce qui n'est pas mesuré. **« Signée hors du build » ne peut donc porter que sur la signature, pas sur la production de la trace.** La trace dirait ce que l'agent a vu tant que le build ne l'a pas aveuglé. Elle ne prouverait pas qu'il ne l'a pas fait. C'est ce point que le propriétaire tranche en premier (points 4 et 5), avant la forme.

### Tronc commun à toute voie qui atteint le seuil

| Élément | Ce qu'il demande | Lu dans le dépôt |
|---|---|---|
| Convertisseur | Il traduit les événements de Tetragon en prédicat `runtime-trace` v0.2. Aucun producteur n'est nommé : il est à écrire (J1). Son exemple nomme Tetragon comme moniteur. *Corrigé par J8* : sept champs sont requis (`monitor`, `monitor.type`, `monitoredProcess` et ses `hostID`, `type` et `event`, `monitorLog`), et non aucun | [`j1-intoto.log`](resultats/j1-intoto.log), lignes 24 et 53 (ligne 241 de la spec) ; [complément de J8](resultats/j8-spec-complement.log) |
| Sujet | Ce que la trace atteste. Pour un build, c'est l'artefact construit, par exemple le résultat `DIGEST_CONSTRUIT` de `construire-image`. Un pod d'essai n'a pas d'artefact : son témoin devrait produire un fichier, dont le digest serait le sujet | [`construire-image.yaml`](../08-trust-plane/politique/taches/construire-image.yaml), lignes 31 et 32 |
| Source des événements | Ils sortent déjà de la VM par la sortie d'un conteneur, jusqu'à Loki (J7 : 168 lignes par pod). Le flux porte le nom du pod, et l'agent voit toute la VM du pod : la trace d'un pod est donc celle de sa VM. Un build ne joint pas Loki : la NetworkPolicy `construction-sans-sortie` refuse toute sortie aux pods de construction, d'après le commentaire de la tâche | [`j7-mesure.log`](resultats/j7-mesure.log), lignes 55 à 57 et 109 à 111 ; [`construire-image.yaml`](../08-trust-plane/politique/taches/construire-image.yaml), lignes 10 et 11 |
| Clé | L'ADR 0003 sépare les clés par usage, et aucune n'est prévue pour une trace. Une clé Transit `trace` dans OpenBao serait un changement de configuration, et un additif à l'ADR 0003, accepté le 02/12 | [ADR 0003](../../../docs/adr/0003-cles-signature.md), lignes 11 à 24 |
| Signataire hors du pod | Deux précédents. Le CronJob de l'espace `horodatage` parcourt Zot et vérifie chaque enveloppe avant de demander un jeton (en service). Les scripts de l'hôte d'administration signent avec `lien` et `vex` (à la main) | [ADR 0003](../../../docs/adr/0003-cles-signature.md), lignes 20, 21 et 36 |
| Consommateur | Aucun. docs/01 cite la trace comme critère d'hermétisme (2c) ; aucune règle de la porte ne la lit (`git grep runtime-trace` : doc 00, docs/01, docs/03 ; sous `poc/`, aucun fichier hors de cette brique) | [docs/01](../../../docs/01-exigences.md), ligne 102 |
| Grafana | Les événements y sont déjà (J7). La signature laisserait une trace dans l'audit d'OpenBao, avec la réserve de l'ADR 0003 : aucune ligne n'a été trouvée pour `lien` | [ADR 0003](../../../docs/adr/0003-cles-signature.md), ligne 65 |

### Trois voies

1. **Essai signé, rien en service.**
   - Un nouveau pod d'essai, comme à J7 : handler `kata-essai`, espace `kube-system`, archive de J6 gardée. Son témoin produit un fichier, dont le digest devient le sujet.
   - Les événements de J7 ne servent pas : le cache est effacé, ils ne restent que dans Loki, et leur témoin n'a pas d'artefact.
   - Le convertisseur et la signature tournent hors du pod.
   - Cette voie ne touche ni l'ADR 0001, ni aucune tâche signée, ni la porte.
   - **Où va la trace signée** : le sujet n'est pas dans Zot, donc un referrer est impossible. L'enveloppe irait en fichier dans `resultats/`, avec la clé publique commitée. La pousser dans le vrai Zot serait un quatrième accord.
   - **Accords nommés** : le pod d'essai (ssh, sudo, deux redémarrages de `rke2-agent`, import, retrait) ; la clé `trace` et sa politique dans OpenBao ; la signature.
   - Le seuil est tenu à la lettre, avec une réserve : la trace n'est pas celle d'un build.
2. **Forme en service.** Elle ajoute au tronc commun :
   - **le noyau `-debug` sous le handler `kata`**. Il change, dans la 08, `KATA_FICHIERS`, le manifeste, `conforme_vm` et `installer`, donc le rejeu, et appelle un additif à l'ADR 0001, accepté. Le `-debug` vient de la même archive attestée. `uname -r` rend `6.18.56` sous les deux noyaux (J4), et `temoin` attend `6.18.56*`. Un handler sous un autre nom est fermé : la porte exige `kata` dans la spec signée ([`kata.sh`](../08-trust-plane/kata.sh), lignes 48 à 59 et 190 à 194 ; [`porte.rego`](../08-trust-plane/politique/porte/porte.rego), lignes 46 à 53) ;
   - **Tetragon en sidecar dans les cinq tâches**, qui appartiennent à des briques closes (05, 06, 07d, 08). Les tâches sont modifiées et re-signées, leurs bundles poussés dans Zot, sans retrait possible. Leurs nouveaux digests vont dans la liste revue `politique/porte/taches.yml`, que l'en-tête décrit ainsi : « jamais écrit par les scripts : ajouter un digest, c'est approuver une version de tâche » ([`taches.yml`](../08-trust-plane/politique/porte/taches.yml), lignes 1 à 5). Ce fichier est sous `politique/porte/` : au propriétaire de dire si cela reste dans cette brique ;
   - **l'image de Tetragon dans le vrai Zot**, puisque la règle des images est en `Deny` dans `builds`. *Lu, non mesuré* : l'image d'un sidecar entrerait dans la provenance de Chains, puisque le banc M1b de la 05 dérive les dépendances des `status.sidecars` comme celles des étapes ([`m1b-provenance-banc.sh`](../05-rpm-mock/resultats/m1b-provenance-banc.sh), ligne 88). Mais aucune tâche du dépôt ne déclare de sidecar (`git grep 'sidecars:'` : 0 ligne) : ce chemin du banc n'a jamais vu de sidecar. Aucune règle de la porte qui la jugerait n'est lue ;
   - **un signataire en service** (CronJob, sur le modèle d'`horodatage`), et l'entrée dans le rejeu (point 8).

   **Accords nommés** : au moins sept, sur des briques closes. Ils couvrent le noyau et `installer`, les builds sous `-debug`, l'image dans Zot, la signature des tâches, les digests approuvés, la clé et le signataire en service.
3. **Arrêt.** La faisabilité est établie par J4 et J7, le seuil n'est pas atteint. La brique se clôt avec cet écart, ou elle attend.

### Inconnues (lectures de la session, non mesurées)

- **Parent faux.** Tekton attend que les sidecars soient prêts avant de lancer les étapes : le drapeau `await-sidecar-readiness` est à `true` ([relevé de la 05](../05-rpm-mock/resultats/m4a-releve.log), ligne 19 ; [rejeu de la 08](../08-trust-plane/resultats/rejeu-bornage.log), ligne 731). Avec une sonde de disponibilité sur Tetragon, les commandes des étapes naîtraient donc après l'agent. Leur parent direct, l'entrypoint de Tekton, naîtrait sans doute avant : son parent serait faux. Seul le drapeau est lu, pas le comportement de Tekton. L'identifiant de conteneur, présent dans les événements (J7), permettrait de rattacher les événements par conteneur.
- **Fin de tâche.** On ne sait pas ce que Tekton fait du sidecar quand les étapes sont finies, ni si les derniers événements sortent avant l'arrêt.
- **Aveuglement détectable ?** Une politique qui trace les appels `bpf` des autres processus signalerait une tentative. Le build en fait peut-être lui-même (runc, BuildKit) : rien n'est lu là-dessus.
- **Sortie des pods de construction** : `construction-sans-sortie` n'est lue que pour `construire-image` ; la 05 a sa propre politique (`construction-rpm-sans-sortie.yaml`), et celles des autres tâches ne sont pas relues.
- **Contexte du sidecar** : `set-security-context` pose un contexte restreint sur les conteneurs ajoutés par Tekton ([README de la 08](../08-trust-plane/README.md), ligne 1507). Son effet sur un sidecar déclaré par la tâche, qui doit être privilégié, n'est pas lu.
- **Coût du `-debug` pour les builds** : il n'est pas mesuré. Le mesurer d'abord ne sert que si la voie 2 est retenue.
- **Mémoire de l'agent** : elle s'ajoute aux limites du pod, puisque la VM suit ces limites (`static_sandbox_resource_mgmt`, réglage en service : à J7, le diff de la configuration d'essai ne portait que sur le noyau). Elle n'est pas mesurée.

### Effort

5 h 07 min 04 s jusqu'à l'additif de J7, pour 1,5 pw estimées. Il est mesuré au [chrono](resultats/chrono.tsv) en deux tronçons : du 03/12 à 20:08:18Z au 04/12 à 00:06:06Z, puis du 04/12 à 08:18:29Z à 09:27:45Z. Les écarts de plus d'une heure sont exclus. Aucune conversion des pw en heures n'est lue (recherche dans `docs/` et le README racine).

*Retouches après relecture du conseiller (après le commit `f1a4e45f`)* : lignes de `KATA_FICHIERS` corrigées (48 à 59) ; absence de consommateur vérifiée sous `poc/` ; image du sidecar dans la provenance passée en « lu, non mesuré » ; conversion des pw « non lue » au lieu de « non fixée » ; destination de la trace de la voie 1 ; recoupement avec l'avis de J3 et risque de falsification en tête ; deux inconnues de la voie 2 ajoutées.

**Recommandation du conseiller, relecture faite après le commit `f1a4e45f`** : la voie 1, « Essai signé ». Elle mesure le tronc commun, dont la voie 2 a besoin de toute façon ; elle ne touche aucune brique close ; et, vu la limite de tête, la voie 2 paierait au moins sept accords pour une trace que le build peut altérer. Elle céderait la place à un choix entre les voies 2 et 3 si le propriétaire refuse la réserve « la trace n'est pas celle d'un build ». Aucune décision n'est inscrite.

**Question du tour suivant** : par quelle voie vise-t-on le seuil (essai signé, forme en service, arrêt), avec cette recommandation. Le choix ne vaudra que la préparation à sec.

## Essai signé (voie 1) : préparation à sec (lectures du dépôt, sans réseau ni ssh)

Choix du propriétaire : « Essai signé (Recommandé) », réponse reçue à 2026-12-04T09:45:00Z (heure du message dans le journal de la session). Il ne vaut que la préparation à sec : la requête externe, le pod, la clé et la signature restent chacun soumis à un accord nommé.

### Ce que la voie 1 ne disait pas (relecture du conseiller, avant écriture)

- **Le schéma du prédicat n'est pas dans le dépôt.** J1 n'en a archivé qu'un résumé : type, version, titres, aucun champ marqué REQUIRED, ligne de l'exemple qui nomme Tetragon ([`j1-intoto.log`](resultats/j1-intoto.log), lignes 22 à 53). Son cache est effacé. Écrire le convertisseur sans le texte des champs reviendrait à les deviner. Il faut donc un relevé de plus, J8 : c'est une requête externe, donc un **quatrième accord**, en écart avec les trois annoncés.
- **La clé `trace` contredit « rien en service » si elle reste.** Son sort se tranche dans la question de la clé :
  - gardée : six clés Transit au lieu de cinq, perdue au prochain rejeu comme les autres ;
  - supprimée : changement de configuration fait par root. La suppression n'a jamais été essayée sur aucune clé en service ([ADR 0003](../../../docs/adr/0003-cles-signature.md), tableau des clés).

  L'additif à l'ADR 0003 sera rédigé ici comme « proposé ». L'ADR accepté n'est pas modifié sans décision.
- **L'enveloppe DSSE ira dans un dépôt public, en base64.** Ni `tools/secrets-depot.sh` ni la relecture avant poussée ne lisent à travers le base64. Le convertisseur gardera donc une liste fermée de champs, et le contrôle portera sur la charge décodée.

### Jalons, dans l'ordre

| Jalon | Ce qu'il fait | Accord nommé | Sortie |
|---|---|---|---|
| J8 | Relevé, en lecture seule, de `spec/predicates/runtime-trace.md` au commit `50bf01716982`, celui de J1 ([`j1-intoto.log`](resultats/j1-intoto.log), ligne 3), par `gh api`. Le journal garde le sha256 du fichier, les noms des champs avec leur numéro de ligne et les clés de l'exemple, sans recopier le texte de la spec ; il passe par le masque d'adresses. Le fichier reste dans `~/.cache` jusqu'au convertisseur | requête externe, sans GITHUB_TOKEN, avec les identifiants enregistrés de `gh` : les requêtes partent sous ton compte GitHub | [prédictions](resultats/j8-predictions.md), journal |
| J9 | Un seul pod d'essai, comme le pod 1 de J7 : `kata-essai`, `kube-system`, noyau `-debug`, archive de J6. Le témoin attend le fichier d'export de Tetragon (comme `lecteur`), puis produit le sujet dans un shell fils né après l'agent. La production du sujet entre ainsi dans la trace, et l'inconnue « parent faux » est mesurée. Le contenu du sujet et sa somme sortent par le journal du témoin, sans `kubectl exec` hors de Tetragon. Les événements et le sujet restent dans `~/.cache/supply-chain-poc/17/j9` jusqu'à l'enveloppe vérifiée | pod (ssh, sudo, deux redémarrages de `rke2-agent`, import, retrait), comme J7 | événements, sujet |
| — | Le convertisseur est écrit sur les champs relevés par J8, puis éprouvé sur les événements réels de J9, sur l'hôte (`python3 -I`). Il garde une liste fermée de champs | aucun (local) | prédicat non signé |
| J10 | Clé Transit `trace`, sur le modèle d'[`openbao-lien-go.sh`](../07d-deb-go126/openbao-lien-go.sh) : relevé, clé ecdsa-p256 non exportable, politique `trace-signature`, secret borné orphelin, essais acceptés et refusés. L'additif « proposé » à l'ADR 0003 vient avant | additif (acceptation) ; clé et politique ; sort de la clé après l'essai | clé publique commitée |
| J11 | Signature hors du pod, sur l'hôte, par `cosign attest-blob --key hashivault://trace`. Sujet par digest comme l'étape `attester` de [`scanner.sh`](../07a-sbom-grype/politique/scanner.sh) ; redirection par `ouvrir` et `fermer` de [`signes-go-4.sh`](../07d-deb-go126/signes-go-4.sh). Vérification par la clé publique ; témoins négatifs (autre clé, prédicat altéré) ; contrôle de la charge décodée ; comptage dans Loki de `transit/sign/trace` (réserve d'audit de l'ADR 0003) | signature | enveloppe dans `resultats/` |

**Ordre** : le pod d'abord, le convertisseur ensuite (conseiller). Aucun événement n'est archivé pour éprouver un convertisseur écrit avant le pod.

**Accords** : cinq au moins (J8, J9, additif, J10, J11), plus le sort de la clé. La voie 1 en annonçait trois.

**Grafana** : les événements de J9 iront dans Loki, comme à J7, et la signature dans l'audit d'OpenBao, sous la réserve de l'ADR 0003. L'enveloppe elle-même sera un fichier de `resultats/`, absent de Grafana : c'est un écart avec l'exigence d'audit, à inscrire au résultat.

**Question de ce tour** : je lance J8 (relevé de la spec) ? Les prédictions sont écrites et commitées (`ea261634`, retouchées ensuite) avant la question.

*Retouches après relecture du conseiller (après le commit `ea261634`)* : P9 compte le chrono ; ce que J8 archive (noms et lignes, pas de texte recopié) ; `50bf01716982` vérifié comme SHA de commit (fonction `arbre` de [`j1-releve.sh`](j1-releve.sh), lignes 62 à 68) ; heures des réponses corrigées ci-dessous.

## J8 : relevé de la spec `runtime-trace` (« Lance J8 (Recommandé) », réponse du propriétaire à 2026-12-04T10:47:37Z)

Passage le 04/12 de 10:48:40Z à 10:48:42Z, au code 0 ([journal](resultats/j8-spec.log)), par [`j8-spec.sh`](j8-spec.sh), commité avant le passage (`e783e68b`). Un complément lit ensuite, localement et sans réseau, le fichier relevé ([complément](resultats/j8-spec-complement.log), 10:49:07Z). Le fichier (`e2b6bad3…`, 342 lignes, blob git recalculé égal à celui annoncé) reste dans `~/.cache/supply-chain-poc/17/j8` jusqu'au convertisseur. Aucun texte de la spec n'est recopié dans le dépôt, hors des titres et de la ligne 241, déjà au journal de J1.

**Prédictions** ([`j8-predictions.md`](resultats/j8-predictions.md)) :

| N° | Tenue ? | Mesure |
|---|---|---|
| P1 | oui | `50bf0171…` se résout en `50bf01716982189898823e90586075f37cd9bb7d`, commit du 21/10/2026 |
| P2 | oui | 342 lignes |
| P3 | oui | type URI et version 0.2.0, lignes 3 et 5 |
| P4 | oui, à la lettre | aucune ligne ne contient `REQUIRED` ; mais voir la correction ci-dessous |
| P5 | oui | ligne 241, `monitor.type` de l'exemple : Tetragon v0.8.4 |
| P6 | oui | douze titres, dans le même ordre (`### Fields` ligne 102, `## Example` ligne 225) |
| P7 | oui | champs de tête `monitor`, `monitoredProcess`, `monitorLog` et `metadata` ; `monitorLog` regroupe `process`, `network` et `fileAccess` |
| P8 | sans objet | voir le format des événements ci-dessous |
| P9 | oui, par construction (aucune capture réseau) | seul `gh api` est appelé ; deux fichiers dans `~/.cache`, deux lignes au chrono |

**Correction d'un fait écrit depuis J1 : le prédicat a des champs requis.** La spec les marque `_required_`, en minuscules et entre soulignés, ce que la recherche de `REQUIRED` de J1 ne voyait pas. Sept lignes de champ sont requises ([complément](resultats/j8-spec-complement.log)) :
- `monitor` et `monitor.type` ;
- `monitoredProcess`, avec `hostID`, `type` et `event` ;
- `monitorLog`, qui doit porter au moins une des listes `process`, `network` ou `fileAccess` (ligne 152 de la spec).

Tout le reste est optionnel, dont `monitor.configSource`, `monitor.tracePolicy` et `metadata` (dates de début et de fin). La phrase « aucun champ requis » du tronc commun et la mention « sans champ `REQUIRED` » de J1 sont corrigées plus haut.

**Format des entrées** (lu dans la spec, sans texte recopié) :
- `monitorLog.process` : format propre au moniteur. L'exemple Tetragon donne `eventType`, `processBinary`, `arguments` et `privileged`.
- `monitorLog.network` : format commun recommandé (`ip`, `hostname`, `port`, `protocol`, `invokingProcess`) ; des champs propres au moniteur sont permis.
- `monitorLog.fileAccess` : des ResourceDescriptor (chemin et digests). La spec avertit qu'un moniteur eBPF ne peut pas garantir le digest d'un fichier lu. Ce champ n'est pas visé par l'essai.
- `monitoredProcess.event` doit identifier de façon unique le passage, pour le relier aux autres attestations du même passage.

**Conséquences pour J9 et pour le convertisseur** (*lecture de la session*, non mesurée) :
- `monitoredProcess.event` : le passage d'essai n'a pas d'identifiant de build. L'UID du pod en tiendrait lieu, et **J9 doit le relever**.
- `metadata.buildStartedOn` et `buildFinishedOn` : les heures de début et de fin du conteneur témoin, que **J9 doit relever** dans l'état du pod.
- `monitorLog.network` : J7 n'a jamais lu l'argument `sock` des événements `tcp_connect` (son analyse portait sur le processus). Les noms de ses champs (adresse et port de destination) sont inconnus. **J9 doit garder les chemins de clés d'un événement de chaque type**, sans valeurs, pour écrire le convertisseur sur des noms lus.
- `monitor.tracePolicy` et `configSource` : la politique `tcp_connect` de J7 est un texte de la session. Son digest et son nom suffiraient.
- `monitoredProcess.hostID` et `type` : il n'existe aucune URI de plateforme ni aucun `buildType` SLSA pour un pod d'essai. Le modèle serait l'URI propre du prédicat de scan de la 07a (`https://supply-chain.example/scan/v1`). Le choix reste à faire à l'écriture du convertisseur.

**J9 préparé** : [prédictions](resultats/j9-predictions.md), écrites et commitées avant la question, après relecture du conseiller (après le commit `e251c960`). Un seul pod, celui du pod 1 de J7. Une sentinelle, posée après le chargement de la politique, fait attendre le témoin. Un marqueur est lancé par le shell né avant l'agent, un autre par un shell fils né après lui. Le sujet est produit par `tee` dans le shell fils, et son digest est recalculé sur l'hôte. Le relevé couvre l'UID, les conteneurs, les heures, la politique et les chemins de clés. Le troisième nom est retiré, et les sorties sont gardées dans `~/.cache`. Le script sera écrit après l'accord.

## J9 : pod d'essai de la voie 1 (« Lance J9 (Recommandé) », réponse du propriétaire à 2026-12-04T11:10:30Z)

Passage le 04/12 de 11:14:03Z à 11:16:07Z, quatre étapes au code 0, par [`j9-pod.sh`](j9-pod.sh) (commité avant le passage, `33a1c453`). Treize prédictions sur quatorze sont tenues ; S10 ne l'est pas (le témoin a duré 5 s, pas 20 à 120 s) ([résultats](resultats/j9-predictions.md#résultats--lance-j9-recommandé--2026-12-04t111030z)).

- **Parent, selon que le parent est né avant ou après que l'agent soit prêt (mesuré sur trois processus, un pod).** Les trois conteneurs démarrent à la même seconde (11:14:51Z), et `tetra status` répond à 11:14:53 ; le `sh` principal du témoin naît donc avant que l'agent soit prêt. Les processus dont le parent est né après ont le bon parent : le marqueur B, le `tee` du sujet et le `nc` B ont pour parent le shell fils (`/bin/sh`, PID 248). Ceux dont le parent est né avant ont un parent faux (`/usr/bin/tetragon`) : le marqueur A, le `nc` A et **l'exécution du shell fils elle-même**. *Lecture de la session, non mesurée sous Tekton* : la commande d'une étape est l'analogue du shell fils, lancée par un entrypoint né avant l'agent ; elle aurait donc un parent faux, et seuls ses descendants un parent juste. L'inconnue « parent faux » de la voie 2 n'est pas levée.
- **Connexions** : l'argument `sock_arg` de `tcp_connect` porte `daddr` et `dport` (avec `saddr`, `sport`, `family`, `protocol`, `type`, `state`, `cookie`). `monitorLog.network` peut donc être rempli à partir de noms lus.
- **Sujet** : un fichier de 65 octets (sha256 `3c1d9f28…`), reconstruit sur l'hôte et égal à la somme du pod ; sa production (`tee`) est dans la trace, avec le bon parent.
- **Relevé** : UID du pod (`monitoredProcess.event` possible), début et fin du témoin (`metadata`), sha256 de la politique (`6671bafd…`), identifiants des conteneurs (le champ `docker` en est un préfixe de 31 caractères). 52 événements (sha256 `c4fd71ef…`), gardés dans `~/.cache/supply-chain-poc/17/j9` avec le sujet, jusqu'à l'enveloppe vérifiée.
- **Retrait complet au premier passage**, troisième nom compris : l'état de containerd revient sans aucun ajout de l'import ; `kata-essai` absent, section `kata` identique, pod de contrôle sans BTF.
- **Grafana** : témoin, lecteur et tetragon comptés dans Loki (13, 52 et 65 lignes).

*Retouche après relecture du conseiller (après le commit `b6f7d581`)* : la lecture pour Tekton était à l'envers (la commande d'une étape aurait un parent faux, pas juste) ; « né avant l'agent » précisé en « avant que l'agent soit prêt », avec les heures de début des conteneurs lues dans le relevé gardé.

**Suite de la voie 1** : le convertisseur, écrit sur les champs de J8 et éprouvé sur ces 52 événements (local, sans accord) ; puis J10 (additif « proposé » à l'ADR 0003, clé `trace`) et J11 (signature), chacun à son accord.

## Convertisseur : événements de J9 vers `runtime-trace` v0.2 (local, sans accord, rien de signé)

Passage le 04/12 à 11:21:14Z, au code 0 ([journal](resultats/conversion.log)), par [`conversion.sh`](conversion.sh) et [`trace_predicat.py`](trace_predicat.py). Les deux scripts et leurs [prédictions](resultats/conversion-predictions.md) ont été commités avant le passage (`c4a6ad3a`). **C1 à C9 tenues.**

- **Forme** : le prédicat seul, comme le `scan.json` de l'étape `attester` de [`scanner.sh`](../07a-sbom-grype/politique/scanner.sh). `cosign attest-blob --predicate` construira l'énoncé, avec le sujet passé par digest.
- **Contenu** ([`j9-predicat.json`](resultats/j9-predicat.json), 6 136 octets, sha256 `d54f082b…`) :
  - les sept champs requis ;
  - 17 exécutions (8 `date`, 6 `busybox`, 1 `sh`, 2 `sleep`) et 2 connexions (127.0.0.1, port 9, `tcp`), seulement celles du conteneur témoin : 19 événements gardés sur 52, comptes inscrits dans une extension de `metadata` ;
  - les heures du témoin et la politique (`j9-connect`, `6671bafd…`).
- **Parent** : il n'est gardé que si son exécution est observée dans le même conteneur. C'est le cas pour 8 entrées, toutes filles du shell fils. Les 9 autres portent « non observé », dont le marqueur A, le `nc` A et l'exécution du shell fils. Aucun parent connu pour faux n'est écrit.
- **Déterminisme** : deux passages donnent les mêmes octets.
- **Sujet archivé** : [`j9-sujet.txt`](resultats/j9-sujet.txt) (sha256 `3c1d9f28…`). La vérification de l'enveloppe restera rejouable une fois le cache effacé.
- **Valeurs proposées, non décidées** (elles seront montrées dans la question de signature) :
  - `hostID` : `https://supply-chain.example/poc/sc-build/kata-essai` ;
  - `type` : `https://supply-chain.example/runtime-trace/essai/v1` ;
  - `event` : `urn:uuid:` suivi de l'UID du pod.

**Caches gardés** : la spec relevée par J8 (`~/.cache/supply-chain-poc/17/j8`) et le relevé de J9 (`17/j9`) restent jusqu'à l'enveloppe vérifiée (J11). Relire la spec coûterait un nouvel accord. **Avant tout nouveau passage de `conversion.sh`** (par exemple si `hostID`, `type` ou `event` changent) : renommer d'abord `conversion.log` et `j9-predicat.json`, que le script réécrit, et sortir ces valeurs des constantes.

**Effort au 04/12 à 11:21:14Z** : 7 h 00 min 33 s au [chrono](resultats/chrono.tsv), pour 1,5 pw estimées, avec la règle de la section « Effort » (écarts de plus d'une heure exclus ; elle redonne 5 h 07 min 04 s jusqu'à 09:27:45Z). Ce total compte une attente de réponse de 55 min 37 s (09:53:03Z à 10:48:40Z), sous le seuil d'une heure. Aucune conversion des pw en heures n'est lue.

**Préalable de J10, relevé** : [`tools/secrets-depot.sh`](../../../tools/secrets-depot.sh) énumère nommément les dossiers de secrets (08, 10, 09, 07d, 07a). Un dossier `17/secrets` pour le secret de la clé `trace` devra y entrer avant la création du secret.

## Additif à l'ADR 0003 : clé Transit `trace` (accepté le 04/12/2026)

**Accepté** par le propriétaire, « Accepter l'additif », réponse reçue à 2026-12-04T12:48:20Z ; sort de la clé : « Supprimée (Recommandé) », même réponse groupée. Le texte est entré dans l'[ADR 0003](../../../docs/adr/0003-cles-signature.md), en fin de fichier, avec le sort choisi à la place de l'alternative.

*Rédigé le 04/12/2026 (2026-12-04T12:02:44Z), à sec, avant J10, sur le modèle de la clé `lien`. L'ADR 0003 accepté n'est pas modifié : le texte ci-dessous n'y entrera, en fin de la section « Sections reprises de la brique 09 et additifs », que si le propriétaire l'accepte. La phrase « cinq clés Transit » et le tableau de la section acceptée ne sont pas réécrits : l'additif dit ce qu'il ajoute.*

**Texte proposé.**

> **Additif (brique 17, voie 1, proposé le 04/12/2026).** Une sixième clé Transit, `trace`, sert à signer le prédicat `runtime-trace` v0.2 de l'essai de la brique 17.
> - **Clé** : `transit/keys/trace` dans l'OpenBao en service (pod `openbao-0`, `sc-confiance`), ecdsa-p256, non exportable, sans sauvegarde en clair, suppression non autorisée à la création, version 1. Elle est créée par un script de la 17, variante d'[`openbao-lien-go.sh`](../07d-deb-go126/openbao-lien-go.sh) : relevé, refus si la clé existe, relecture, clé publique exportée et commitée dans `resultats/trace-cle-publique.pem`, contrôle que les autres clés Transit n'ont pas changé.
> - **Accès** : aucun rôle. Une politique `trace-signature`, calque de [`lien-signature`](../09-openpgp-signing/politique/lien-signature.hcl) : lecture de `transit/keys/trace`, signature par `transit/sign/trace`, révocation de soi. Ni les autres clés, ni export, ni sauvegarde, ni configuration de la clé, ni renouvellement, ni `kv/`. Un secret de service orphelin, cette politique seule, sans la politique `default`, non renouvelable, de 72 h comme `lien`. Le script l'écrit dans `~/.cache/supply-chain-poc/17/secrets` (0700), que la session ne lit ni ne liste jamais.
> - **La politique borne la clé, pas le contenu signé.** « Ne signer que des traces » est une règle d'usage, que rien ne mesure.
> - **Signataire** : l'hôte d'administration, hors du pod, à la main (J11), par `cosign attest-blob --key hashivault://trace` à travers une redirection de port. Aucun signataire en service.
> - **Ce que la clé atteste** : un prédicat produit par le convertisseur de la 17 à partir des événements de Tetragon dans l'invité Kata d'un pod d'essai. Ce n'est pas la trace d'un build (réserve de la voie 1). Aucun consommateur : aucune règle de la porte ne lit `runtime-trace`.
> - **Rejeu** : la clé n'entre pas dans `rejeu.sh`. Un rejeu de zéro qui recrée OpenBao la perd ; l'enveloppe archivée reste vérifiable par la clé publique commitée.
> - **Secret après J11** : révoqué par lui-même (`auth/token/revoke-self`) une fois l'enveloppe vérifiée, sinon expiré au bout de 72 h. La révocation de soi n'a jamais été essayée pour `lien`.
> - **Sort de la clé après J11**, tranché dans la question de J10 : gardée (six clés Transit, la sixième sans secret valide) ou supprimée (configuration `deletion_allowed=true` puis suppression, par le jeton root, après la vérification de J11).
> - **Audit** : J10 et J11 comptent dans Loki, par Grafana, les lignes qui citent `transit/keys/trace`, `transit/sign/trace` et `trace-signature`. Ce sont des comptes, jamais les corps. Pour `lien`, ce compte a donné zéro le 26/11 et le 01/12 (réserve de « Cérémonie ») ; s'il donne zéro, la réserve s'étend à `trace`.
> - **Écart avec le doc 02, §6** : clé absente du tableau, comme `scanner`, `vex` et `lien`.

**Lectures qui appuient le texte** (dépôt, sans réseau ni ssh) :
- **Aucun script en service ne compare la liste des clés Transit à une liste fixe.** Les fonctions `cles` d'[`openbao-lien-go.sh`](../07d-deb-go126/openbao-lien-go.sh) (ligne 72), d'[`o5-openbao.sh`](../09-openpgp-signing/o5-openbao.sh) (ligne 65) et de [`vex-openbao.sh`](../07a-sbom-grype/vex-openbao.sh) (ligne 92) comparent l'avant et l'après d'une seule étape. Les listes fixes (`chains lien scanner tsa`) ne sont que dans les bancs jetables. `vex-openbao.sh` essaie la signature avec quatre clés nommées (ligne 308) : une sixième clé n'y change rien. Dans la 08, la 19 et la 20, hors journaux et `.md`, les fichiers qui citent `transit` ne lisent qu'une clé nommée (`chains`, `tsa`) ou l'audit de `transit/sign/chains` ; aucun n'énumère les clés. Une clé `trace` gardée ne casse donc aucune brique close (*lu, non mesuré*).
- **La suppression d'une clé Transit n'a jamais été mesurée.** Le banc T3 de la 07b mesure seulement le refus de `deletion_allowed=true` par le jeton `vex` ([`07b-t3-banc.sh`](../07a-sbom-grype/resultats/07b-t3-banc.sh), ligne 532). Le banc de rejeu des VEX supprime une clé `ancienne` sans lire le résultat (`|| true`, [`07b-rejeu-vex-banc.sh`](../07a-sbom-grype/resultats/07b-rejeu-vex-banc.sh), ligne 68). *De mémoire, non lu, à infirmer* : OpenBao refuse `delete` tant que `deletion_allowed` est faux.
- **`tools/secrets-depot.sh` saute un fichier absent** (`[ -f "$f" ] || continue`, comme pour la 07d). Le secret `17/secrets/openbao-trace.secret` y est ajouté avant J10, dans un commit à part, sans effet tant que le fichier n'existe pas.

**Prédictions de J10** : [`j10-predictions.md`](resultats/j10-predictions.md), écrites et commitées avant la question, retouchées après relecture du conseiller (témoin positif de l'audit, accords nommés).

**Recommandation du conseiller, relecture faite après le commit `bbc2530c`** : clé **supprimée** après J11. Ce sort suit le choix « rien en service » ; il mesure pour la première fois une suppression, sur une clé dont rien ne dépend ; la clé publique commitée vérifie toujours l'enveloppe ; si la suppression échoue, on retombe sur « gardée », dans un état connu. Conditions : la suppression vient seulement après l'enveloppe vérifiée et commitée ; ses prédictions sont écrites avant la question de J11 ; le script s'arrête sans réessai au moindre écart ; les cinq autres clés sont relues après. Elle cède à « gardée » si le propriétaire refuse un changement de configuration de plus par root. À l'acceptation, le texte entre dans l'ADR avec le sort choisi, pas l'alternative ouverte. Aucune décision n'est inscrite. Le script de J10 sera écrit après l'accord et commité avant le passage.

## J10 : clé Transit `trace` (« Supprimée (Recommandé) », réponse du propriétaire à 2026-12-04T12:48:20Z)

Passage le 04/12 de 12:51:00Z à 12:51:47Z, quatre étapes au code 0, par [`j10-cle.sh`](j10-cle.sh) (commité avant le passage, `2f1e24ac`) et la politique [`trace-signature.hcl`](politique/trace-signature.hcl). **T1 à T9c tenues, T10 tenue en partie** ([prédictions et résultats](resultats/j10-predictions.md)).
- **Clé** : `transit/keys/trace`, ecdsa-p256, non exportable, version 1 ; [clé publique](resultats/trace-cle-publique.pem) commitée (SPKI `5dc687f8…`). Les cinq autres clés sont inchangées.
- **Accès** : politique `trace-signature`, secret de service orphelin de 72 h (fin au plus tard le 2026-12-07T12:51:09Z), dans `17/secrets`. 2 essais acceptés, 12 refusés, dont les signatures avec les cinq clés en service. Une signature d'essai d'un texte fixe est vérifiée par `openssl`.
- **Audit** : le fichier d'audit du pod cite la clé (16 lignes), la signature (2) et la politique (33). Au premier passage, la requête de G2 (`{job=~".+"}`) rendait zéro dans Loki, et j'en avais conclu à une absence. Le [complément](resultats/j10-audit-2.log) montre que ce sélecteur ne voit aucune ligne du pod : sous `{espace="openbao", pod="openbao-0"}`, Loki compte 16, 2 et 33 lignes, les comptes du fichier. **L'audit de `trace` est consultable dans Grafana.** La réserve de `lien` (G2) vient de la même requête : elle pourrait être un effet du sélecteur (lu, non mesuré), et c'est à toi de dire si on la requalifie.
- **Effort au 04/12 à 12:55:24Z** : 8 h 34 min 43 s au [chrono](resultats/chrono.tsv), pour 1,5 pw estimées, avec la règle de la section « Effort » (un seul écart exclu, la nuit du 04/12 de 00:06:06Z à 08:18:29Z). Ce total compte deux attentes de réponse de moins d'une heure. Aucune conversion des pw en heures n'est lue.
- **Échéance du secret** : 2026-12-07T12:51:09Z. Passé cette date, J11 demanderait un nouveau secret, donc un nouvel accord. *Sans objet depuis J11 : secret révoqué le 04/12.*
- **Suite** (*fait : voir J11*) : J11, la signature du prédicat par `cosign attest-blob --key hashivault://trace`, puis la révocation du secret et la suppression de la clé, sur accord. Les prédictions de J11 sont écrites avant la question ([`j11-predictions.md`](resultats/j11-predictions.md), U1 à U15, conditionnelles aux valeurs de `hostID`, `type` et `event`).

## J11 : signature de la trace, révocation du secret et suppression de la clé (« Lance J11 (Recommandé) », réponse du propriétaire à 2026-12-04T14:00:04Z)

Passages le 04/12 de 14:04:03Z à 14:05:11Z, tous au code 0, par [`j11-trace.sh`](j11-trace.sh) (commité avant le passage, `8d5d8527`). **U1 à U15 tenues** ([prédictions et résultats](resultats/j11-predictions.md)). Valeurs de `hostID`, `type` et `event` acceptées telles quelles.
- **Trace signée** : le prédicat `runtime-trace` v0.2 de J9 est signé par `cosign attest-blob --key hashivault://trace`, à travers une redirection de port fermée après ; sujet `j9-sujet.txt` (`3c1d9f28…`) ; [enveloppe](resultats/j11-trace.bundle.json) (bundle v0.3, clé publique seule, sans journal de transparence, sha256 `67479f55…`) et [énoncé décodé](resultats/j11-enonce.json) commités en `67737feb`, avant toute révocation.
- **Vérification** : hors réseau, par la clé publique commitée (`Verified OK`) ; prédicat égal en JSON à celui du convertisseur ; quatre témoins refusés (autre clé, prédicat altéré, autre entrée, autre type).
- **Secret** : révoqué par lui-même (première fois pour un secret orphelin posé par root, modèle `lien` ; la 07a la mesurait déjà pour ses rôles) ; lecture refusée ensuite (403), accesseur invalide ; fichiers effacés. `tools/secrets-depot.sh` passe de 58 à 57 motifs : il lisait bien le secret `trace`.
- **Clé** : `deletion_allowed=true` puis suppression par root, au premier essai (première suppression de clé Transit dans l'OpenBao en service) ; cinq clés Transit inchangées, comme avant J10 ; la politique `trace-signature` reste, sans clé ni secret. Après la suppression, l'enveloppe se vérifie toujours par la clé publique commitée.
- **Audit** : sous le sélecteur du pod, Loki compte 16, 2 et 8 lignes pour la clé, la signature et la politique depuis le début de J11, les écarts exacts du fichier d'audit : consultable dans Grafana.
- **Effort au 04/12 à 14:05:39Z** : 9 h 44 min 58 s au [chrono](resultats/chrono.tsv), pour 1,5 pw estimées, avec la règle de la section « Effort » (un seul écart exclu, la nuit du 04/12). Les heures de la rédaction des prédictions, de la réponse et de deux commits sont inscrites au chrono après coup, depuis des mesures. Aucune conversion des pw en heures n'est lue.
- **Seuil** « Trace Tetragon `runtime-trace` signée » : atteint par la voie 1, avec la réserve « la trace n'est pas celle d'un build » (pod d'essai, rien en service). La clôture est au propriétaire.

## Bilan de clôture (proposé, puis accepté : « Clore avec réserves (Recommandé) », réponse du propriétaire à 2026-12-04T14:10:11Z)

**Seuil du tableau** (README racine, ligne 137) : « Trace Tetragon `runtime-trace` signée ». Atteint à la lettre par J11, par la voie 1 retenue avec sa réserve.

**Points 3 à 8 du cadrage** (lecture de la session) :
- **3, contenu** : couvert pour l'essai : exécutions et connexions du seul conteneur témoin, parent gardé seulement s'il est observé, sujet = un fichier produit par le témoin. Les accès aux fichiers ne sont pas tracés ; aucun lien avec la provenance de Chains (réserve).
- **4, signée hors du build** : couvert. Convertisseur à nous ; signature sur l'hôte d'administration par la clé Transit `trace` (additif à l'ADR 0003) ; enveloppe en fichier dans `resultats/`, pas dans Zot. L'agent qui observe reste dans la VM du build (limite de tête).
- **5, ce qu'une trace prouve** : un témoin positif existe (marqueurs A et B, deux `nc` vus, J9) ; mais le parent est faux pour les processus nés avant l'agent, et l'agent est falsifiable depuis le pod (réserves).
- **6, couverture** : **non couvert**. Aucune tâche de `builds` n'est tracée ; c'est la réserve « la trace n'est pas celle d'un build ». Rien dans le cadrage ne fait de ce point une condition du seuil.
- **7, Grafana** : couvert en partie. Les événements de Tetragon (J7, J9) et l'audit de la clé (J10, J11) sont dans Loki ; l'enveloppe signée n'y est pas.
- **8, rejeu** : tranché pour la clé par l'additif (hors de `rejeu.sh`, enveloppe vérifiable par la clé publique commitée). Tetragon n'est pas en service : rien à rejouer.

**Réserves si la brique est close** :
- la trace est celle d'un pod d'essai, pas d'un build ; rien en service, aucun consommateur (aucune règle de la porte ne lit `runtime-trace`) ;
- l'agent est dans la VM du build : API gRPC en TCP sans TLS, aveuglement ou falsification possibles depuis le pod ;
- le parent est faux pour les processus nés avant l'agent ;
- l'enveloppe n'a ni horodatage ni entrée de journal de transparence, et la clé est supprimée : la date de signature n'est pas prouvable ;
- l'énoncé est en `Statement/v0.1` (forme de cosign v3.1.4) ;
- la politique `trace-signature` reste dans OpenBao, sans clé ni secret ;
- effort de 9 h 44 min 58 s au chrono pour 1,5 pw, sans conversion des pw en heures lue.

**Recommandation du conseiller, relecture faite après le commit `259e37f8`** : « Clore avec réserves ». Le seuil est atteint à la lettre, par la voie choisie avec cette réserve ; la voie 2 toucherait des briques closes et bute sur la limite de l'agent. Elle cède à « Garder ouverte » si le propriétaire juge que le point 6 (couverture des tâches de `builds`) est une condition du seuil.

**Décision** : brique 17 **close le 04/12/2026 avec réserves**, celles listées ci-dessus. Caches `17/j6`, `17/j8` et `17/j9` gardés (« Les garder », même réponse).

## Décisions

| Heure (UTC) | Réponse, verbatim | Question | Effet |
|---|---|---|---|
| 2026-12-03T20:08:18Z | « 17 (trace Tetragon) » | La 13b est en attente. Quelle est la priorité maintenant ? | Ouverture à sec |
| 2026-12-03T20:15:54Z | « Lance J1 (Recommandé) » | Je lance J1 de la 17, le relevé à distance en lecture seule […] ? | J1 fait |
| 2026-12-03T20:29:06Z | « Sain » | Quel verdict inscrit-on au doc 04 pour Tetragon (cilium/tetragon) ? […] | Point 1 tranché ; Tetragon « Sain » au doc 04 (ligne 130), chemin critique non tranché |
| 2026-12-03T20:41:58Z | « Processus dans l'invité » | Point 2 de la 17 : pour les cinq tâches sous Kata, que doit voir la trace au minimum ? […] | Point 2 tranché, à sec ; faisabilité non établie |
| 2026-12-03T20:50:44Z | « Lance J2 (Recommandé) » | Je lance J2 de la 17 ? C'est un relevé à distance en lecture seule des prérequis noyau de Tetragon […] | J2 fait |
| 2026-12-03T21:14:07Z | « Lance J3 (Recommandé) » | Je lance J3 de la 17 ? C'est un relevé à distance en lecture seule des 3 avis de sécurité de Tetragon […] | J3 fait |
| 2026-12-03T21:58:22Z | « Essai complet » | Brique 17 : comment met-on à l'essai « Processus dans l'invité » ? […] | Essai complet retenu, à sec ; voie à choisir |
| 2026-12-03T22:17:08Z | « Voie politiques » | Par quelle voie fait-on l'essai complet : voie « politiques » (Recommandé), voie « bascule », ou revenir à l'essai du noyau seul ? | Voie « politiques » retenue, à sec ; recommandation du conseiller donnée à la demande du propriétaire (22:07:38Z) |
| 2026-12-03T22:21:50Z | « Lance J4 (Recommandé) » | Je lance J4 de la brique 17 (pose, mesure et retrait du noyau d'essai) ? | J4 fait : BTF présent sous le `-debug`, tout retiré |
| 2026-12-03T22:42:47Z | « Je regarde la VM » | Que fait-on pour sc-stockage, injoignable depuis le 02/12 ? […] | Le propriétaire examine `sc-stockage` lui-même ; aucune action de la session sur la VM ; suite de la 17 en attente |
| 2026-12-03T22:45:03Z | « non fait le toi » | (réponse au message de 22:42Z : le propriétaire confie l'examen de `sc-stockage` à la session) | Accord : examiner `sc-stockage` et la redémarrer proprement (l'option disait « tu vérifies ou redémarres toi-même ») ; ni arrêt forcé, ni sudo sur l'hôte, ni changement dans la VM ; [diagnostic](resultats/sc-stockage-diagnostic.log). Redémarrage propre (ACPI) à 22:49:37Z, ssh revenu à 22:50:24Z, nœud `Ready`, Zot et Grafana en HTTP 200 depuis l'hôte. Piste : mise à jour automatique du 02/12 à 06:37Z (libc6, systemd ré-exécuté, `systemd-networkd` redémarré), réseau non reconfiguré (`wait-online` expiré à 06:39:14Z), adresse DHCP perdue vers 07:05Z sans ligne DHCP lue au journal ; cause non établie |
| 2026-12-03T22:55:23Z | « Lis les 2 VM (Recommandé) » | Je lis sc-build et sc-confiance par ssh, en lecture seule ? | Lecture faite ([journal](resultats/vm-mises-a-jour.log)) : même mise à jour le 02/12 sur les trois VM ; sc-build et sc-confiance ont aussitôt un bail DHCP après le redémarrage de `systemd-networkd`, sc-stockage aucun ; les trois minuteurs repassent le 04/12 entre 06:00Z et 06:48Z |
| 2026-12-03T23:02:25Z | « Lis l'attente » | Pour les mises à jour du 04/12 : « Lis l'attente » (Recommandé), « Suspends les trois », ou « Laisse en l'état » ? | Lecture faite : aucun paquet en attente sur les trois VM (listes locales) ; condition de suspension non remplie, aucun minuteur touché |
| 2026-12-03T23:25:09Z | « Variante kube-system (Recommandé) » | Brique 17 : dans quel espace fait-on l'essai de Tetragon dans l'invité Kata ? […] | Variante `kube-system` retenue, à sec, recommandée par le conseiller : pod d'essai sous `kata-essai` dans `kube-system`, aucune politique changée ; il porte les contraintes de `builds` et son jumeau est jugé en dry-run avant tout passage ; origine de l'image à poser à part |
| 2026-12-03T23:50:02Z | « Archive sur sc-build (Recommandé) » | Brique 17 : d'où vient l'image de Tetragon pour l'essai dans kube-system ? […] | Archive importée sur `sc-build` retenue, à sec, recommandée par le conseiller ; rien dans Zot ; retrait contrôlé |
| 2026-12-03T23:57:29Z | « Lance J5 (Recommandé) » | Je lance J5 de la brique 17 ? C'est un relevé à distance en lecture seule de Tetragon v1.8.0 […] | J5 fait : image `quay.io/cilium/tetragon:v1.8.0` (amd64 `ecd2dc7d…`, 97 657 124 octets), vérification sans clé par identité exacte, chart en `hostNetwork` avec montages de l'hôte |
| 2026-12-04T00:06:06Z | « j6 mais on peut compact avant ? » | Je lance J6 de la brique 17 ? Il vérifie par cosign la signature de l'index […] puis télécharge la variante amd64 […] | Accord pour J6 tel que posé (vérification puis téléchargement dans `~/.cache`, ni ssh, ni import, ni pod), message libre envoyé pendant le tour (heure de sa mise en file dans le journal de la session) ; passage après le `/compact` demandé ; script écrit après l'accord et commité avant le passage. J6 fait le 04/12 (08:18:44Z à 08:18:56Z) : Q1 à Q5 tenues, Q6 en Mo décimaux seulement, archive `bf5fbd96…` gardée dans `~/.cache` |
| 2026-12-04T09:11:25Z | « Lance J7 (Recommandé) » | Je lance J7 de la brique 17 (Tetragon dans l'invité Kata) ? […] | Accord nommé pour J7 tel que posé : lectures préalables, ssh et sudo sur `sc-build`, repose du noyau `-debug` et du handler `kata-essai` (deux redémarrages de `rke2-agent`, rattrapage suspendu), import de l'archive dans containerd, RuntimeClass, deux pods privilégiés dans `kube-system`, `kubectl exec` dans Tetragon, deux pods de contrôle dans `builds`, retrait ; recommandation du conseiller ; script écrit après l'accord et commité avant le passage |
| 2026-12-04T09:45:00Z | « Essai signé (Recommandé) » | Brique 17 : par quelle voie vise-t-on le seuil « Trace Tetragon runtime-trace signée » ? […] | Voie 1 retenue, à sec, recommandée par le conseiller : essai signé dans un pod d'essai, enveloppe en fichier, rien en service ; réserve « la trace n'est pas celle d'un build » ; préparation : J8 (relevé de la spec, quatrième accord en écart), J9 (pod), convertisseur, J10 (clé `trace`, additif proposé), J11 (signature) |
| 2026-12-04T10:47:37Z | « Lance J8 (Recommandé) » | Brique 17, voie 1 : je lance J8 ? C'est un relevé en lecture seule de spec/predicates/runtime-trace.md […] au commit 50bf01716982 […] | Accord nommé pour J8 tel que posé (requête externe vers `api.github.com` seul, sous le compte GitHub du propriétaire, sans GITHUB_TOKEN ; quatrième accord de la voie 1, en écart) ; script [`j8-spec.sh`](j8-spec.sh) écrit après l'accord et commité avant le passage |
| 2026-12-04T11:10:30Z | « Lance J9 (Recommandé) » | Brique 17, voie 1 : je lance J9, le pod d'essai qui produit les événements et le sujet de la trace ? […] | Accord nommé pour J9 tel que posé : lectures préalables, ssh et sudo sur `sc-build`, repose du noyau `-debug` et du handler `kata-essai` (deux redémarrages de `rke2-agent`, rattrapage suspendu), import de l'archive de J6, RuntimeClass, deux dry-runs, un pod privilégié dans `kube-system`, `kubectl exec` dans Tetragon (status, politique, sentinelle), deux pods de contrôle dans `builds`, retrait troisième nom compris ; sorties gardées dans `~/.cache` ; script [`j9-pod.sh`](j9-pod.sh) écrit après l'accord et commité avant le passage |
| 2026-12-04T12:48:20Z | « Accepter l'additif » | Brique 17, voie 1 : accepte-t-on l'additif à l'ADR 0003 tel qu'il est rédigé dans le README de la 17 […] ? | Additif accepté, inscrit en fin de l'ADR 0003 avec le sort choisi |
| 2026-12-04T12:48:20Z | « Supprimée (Recommandé) » | Si l'additif est accepté tel quel […] : je lance J10 ? […] Et que devient la clé après J11 ? | Accord nommé pour J10 tel que posé (relevé, clé `trace`, politique, secret de 72 h, signature d'essai d'un texte fixe, douze essais refusés, comptes d'audit, commit de la clé publique) ; clé supprimée après l'enveloppe vérifiée et commitée de J11, sous les conditions du conseiller ; recommandation du conseiller ; script écrit après l'accord et commité avant le passage |
| 2026-12-04T14:00:04Z | « Lance J11 (Recommandé) » | Brique 17, J11 (prédictions U1 à U15 commitées en 915c3050). Valeurs du prédicat à signer : hostID […], type […], event […]. […] Je lance J11 ? | Valeurs acceptées telles quelles ; accord nommé pour J11 tel que posé (redirection, signature par `hashivault://trace` sans Rekor ni Zot, vérification et témoins, commit de l'enveloppe, révocation de soi, `deletion_allowed=true` et suppression de la clé par root, relectures, comptes d'audit, effacement des fichiers du secret) ; recommandation du conseiller ; script écrit après l'accord et commité avant le passage. J11 fait : U1 à U15 tenues, clé supprimée |
| 2026-12-04T14:10:11Z | « Clore avec réserves (Recommandé) » | Brique 17 : J11 est fait (U1 à U15 tenues). […] Le seuil « Trace Tetragon runtime-trace signée » est atteint par la voie 1, avec des réserves […]. Que fait-on de la 17 ? | Brique close avec les réserves du bilan de clôture ; recommandation du conseiller ; docs/03, README racine et README de la 17 |
| 2026-12-04T14:10:11Z | « Les garder » | Les caches de la 17 dans ~/.cache/supply-chain-poc/17 (j6 […] ; j8 […] ; j9 […]) ne servent plus à J11. Que fait-on ? | Rien n'est effacé ; `conversion.sh` reste rejouable |

*Correction des heures (04/12/2026, après relecture du conseiller)* : pour les réponses aux questions à choix, l'heure inscrite venait de la dernière ligne du journal de la session qui contenait le texte de la question et le mot `answered`. Cette ligne était la commande de lecture de la session elle-même, 2 à 4 s après la réponse. L'heure exacte est celle de l'enregistrement `user` qui porte la réponse. Les heures des messages libres (22:17:08Z à 23:02:25Z, 00:06:06Z) et celle de 09:45:00Z sont exactes. Les heures inscrites plus haut, dans les scripts, les prédictions, docs/03, le doc 04 et le README racine ne sont pas réécrites ; la table suivante les corrige :

| Inscrite | Exacte |
|---|---|
| 2026-12-03T20:08:18Z | 2026-12-03T20:08:14Z |
| 2026-12-03T20:15:54Z | 2026-12-03T20:15:50Z |
| 2026-12-03T20:29:06Z | 2026-12-03T20:29:02Z |
| 2026-12-03T20:41:58Z | 2026-12-03T20:41:55Z |
| 2026-12-03T20:50:44Z | 2026-12-03T20:50:41Z |
| 2026-12-03T21:14:07Z | 2026-12-03T21:14:05Z |
| 2026-12-03T21:58:22Z | 2026-12-03T21:58:18Z |
| 2026-12-03T23:25:09Z | 2026-12-03T23:25:06Z |
| 2026-12-03T23:50:02Z | 2026-12-03T23:50:00Z |
| 2026-12-03T23:57:29Z | 2026-12-03T23:57:26Z |
| 2026-12-04T09:11:25Z | 2026-12-04T09:11:22Z |
