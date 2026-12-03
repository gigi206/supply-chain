# Brique 17 : hermeticity-trace (cadrage à sec, ouverte le 03/12/2026)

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
| Tetragon | **Employé nulle part, sans verdict au doc 04.** Une seule ligne au relevé Scorecard (n/d), aucune ligne de verdict. La 08c le cite parmi les candidats écartés de son périmètre : « Aucun n'entre dans cette brique sans passage au doc 04 ». **Un verdict du propriétaire vient donc avant tout usage.** Le doc 00 note qu'il faut le CLI Scorecard et un jeton pour son score | [doc 04](../../../docs/04-sante-projets.md), ligne 85 ; [README de la 08c](../08c-durcissement/README.md), ligne 1298 ; [doc 00](../../../docs/00-etude-existant.md), ligne 378 |
| `runtime-trace` | **Aucune trace produite.** Le doc 00 prévoit « une trace Tetragon au format in-toto `runtime-trace`, signée hors du build, plus le replay indépendant », comme troisième élément de la preuve d'hermétisme. Il ajoute : « Une trace « vide » seule reste une preuve faible ». Le prédicat in-toto n'est pas relu ici | [doc 00](../../../docs/00-etude-existant.md), lignes 172 à 178 ; [docs/01](../../../docs/01-exigences.md), ligne 102 |
| Signée | **Rien de signé pour une trace.** Les clés du PoC suivent l'ADR 0003, accepté le 02/12. Aucune clé n'est prévue pour une trace | [index des ADR](../../../docs/adr/README.md) |
| Les deux autres éléments de la preuve d'hermétisme (doc 00) | **En place, mesurés par d'autres briques.** Prévention : construction sans sortie, refus des adresses publiques pour tout l'espace `builds` sauf les quatre tâches de prefetch (test 6 : 36 OK, 0 KO). Replay indépendant : brique 10, close. Configuration attestée : non relue ici | [ADR 0001](../../../docs/adr/0001-runtime-isolation.md), décision définitive, ligne « Sortie réseau des constructions » |

## Ce qui pèse sur la trace (lu)

- **Les constructions tournent sous Kata.** Kata 4.3.1, RuntimeClass `kata` réservée à la zone build ; les tâches de la voie A tournent en pod Kata privilégié, root dans l'invité ([ADR 0001](../../../docs/adr/0001-runtime-isolation.md), décision définitive, ligne « Isolation des constructions »).
- **Hubble a déjà cette limite.** La 19b écrit : « Hubble voit des flux par pod, pas par conteneur, ni par processus dans la VM Kata » ([README de la 19b](../19b-journalisation/README.md), ligne 637).
- *Lecture de la session, non mesurée* : un agent eBPF sur le nœud voit le noyau de l'hôte. Les processus d'un build sous Kata tournent dans le noyau de la VM invitée. Tetragon posé sur `sc-build` ne verrait donc pas les processus du build, seulement ceux de l'hyperviseur. C'est à vérifier dans la documentation de Tetragon et de Kata, puis à mesurer.
- **L'export de flux de Hubble (J7 de la 19b) n'est pas dans le rejeu** : posé à la main le 20/11, absent de `rejeu.sh` ([docs/03](../../../docs/03-validation-briques.md), ligne 92). Son état dans le cluster n'est pas relu ici.
- **Zot** était injoignable depuis l'hôte le 03/12 à 15:02Z (passage 1 de J2 de la 11, cause non établie). Ce n'est pas remesuré. Publier une trace signée en referrer passerait par lui.

## Points qu'aucun document ne fixe

Ces points sont ouverts. Aucun n'est tranché ici, et la session n'y propose aucun seuil.

1. **Verdict de Tetragon au doc 04.** Il vient avant tout usage (08c). S'il entre dans la chaîne de preuve, il est sur le chemin critique, avec un plan de sortie.
2. **Kata.** Que doit voir la trace : les processus dans l'invité, l'hyperviseur, ou seulement les flux réseau du pod ? Voir la lecture de la session plus haut.
3. **Contenu de la trace.** Événements retenus (exécutions, connexions, fichiers), filtre par tâche, sujet de l'attestation (artefact construit ou exécution de tâche), lien avec la provenance de Chains.
4. **« Signée hors du build ».** Par quel composant, avec quelle clé (une clé nouvelle dans OpenBao serait un changement de configuration), et où la trace est publiée.
5. **Ce qu'une trace prouve.** Le doc 00 juge faible une trace « vide » seule. Il reste à dire ce qui la rend probante : un témoin positif, comme à J7 de la 19b, ou autre chose.
6. **Couverture.** Toutes les tâches de `builds`, ou les constructions seulement. Les tâches de prefetch ont des sorties permises.
7. **Grafana.** Le propriétaire veut tout consultable dans Grafana. Il reste à dire si la trace y va (Loki), et sous quelle forme.
8. **Rejeu.** La pose de Tetragon et de sa trace entre-t-elle dans le rejeu de zéro ?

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

## J1 proposé (non lancé) : relevé à distance, en lecture seule

Rien n'est installé ni exécuté depuis l'extérieur. Seuls des textes sont lus.

1. **Santé de Tetragon** (`cilium/tetragon`) : `tools/health/scorecard.sh` (`api.securityscorecards.dev` ; « n/d » attendu, d'après le doc 00) et `gh api` (releases, dernier commit, SECURITY.md, avis publiés, signatures des images et du chart). Auteurs et fusionneurs comptés, pas nommés.
2. **Kata**, dans la documentation de Tetragon à la dernière étiquette : ce qui est dit des runtimes à VM (Kata, gVisor).
3. **Prédicat `runtime-trace`** dans le dépôt `in-toto/attestation` : champs requis, version, statut.

Hôtes : `api.securityscorecards.dev` et `api.github.com`. **`gh` sert les identifiants enregistrés du propriétaire** (trousseau) : les requêtes partent sous son compte GitHub, sans `GITHUB_TOKEN` dans l'environnement. Les points 1 à 8 restent ouverts ; ils se tranchent après J1, avec le propriétaire.
