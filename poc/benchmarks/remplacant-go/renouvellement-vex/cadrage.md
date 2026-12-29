# Renouveler les deux VEX de sample-app : préparation à sec

Demande du propriétaire, verbatim : « Prépare à sec le renouvellement des deux VEX » (2026-12-29). Rien n'est signé, allumé, écrit dans Zot
ni changé sur la branche principale. Les VEX de `f5e6bcb0` (image) et `17cc214b` (deb) échoient le 2026-12-31 vers 20:09 UTC.

## Deux sujets séparés

- **A, renouveler** : les 5 énoncés sur `chi`, déjà validés, avec une date neuve. C'est ce qui a été fait le 01/12.
- **B, contenu neuf** : 6 entrées apparues depuis avec la base de Grype. L'ADR 0004 (choix 5) réserve ces énoncés au propriétaire. Ce document
  donne des faits et le précédent de novembre, **sans recommandation**.

## Les 11 entrées

Relevées le 28/12 sur le deb Ubuntu `9a39e898` (bundle signé gardé sur l'hôte). Même Go 1.26.11 et même `chi` 5.2.3 que nos deux artefacts :
que **leurs** scans trouvent les mêmes 11 est une **prédiction**, à lire au prochain scan. Le deb `17cc214b` en avait 11 au 27/12 (nombre seul).
Aucune n'est une KEV.

Règle de novembre (tri du deb, `07b-carte.md`) : A = aucun paquet visé n'est lié ; B = paquet lié, symboles listés absents, « fragile » ;
C = un symbole listé est lié, `vulnerable_code_not_present` exclu. Seule la classe A (et ses assimilées) avait reçu un VEX.

| Entrée | Paquet | Mesure dans les deux binaires | Classe |
|---|---|---|---|
| les 5 de `chi` déjà couvertes | chi 5.2.3 | paquet `middleware` non lié | A |
| `GO-2026-6824` | chi 5.2.3 | paquet `middleware` non lié, comme les 5 | A |
| `GO-2026-7037` (High) | stdlib 1.26.11 | `net/http` et `mime/multipart` liés, symboles listés absents | B |
| `GO-2026-7039` (Medium) | stdlib 1.26.11 | `mime/multipart` lié, symboles listés absents | B |
| `GO-2026-7049` (Low) | stdlib 1.26.11 | `net/http` lié, symboles listés absents | B |
| `GO-2026-7051` (High) | stdlib 1.26.11 | symboles listés absents, **mais** le code IDNA est lié (`vendor/golang.org/x/net/idna`, appelé par `httpproxy.idnaASCII`) | B, avec réserve |
| `GO-2026-7052` (High) | stdlib 1.26.11 | **trois symboles listés sont liés** (serveur HTTP/2) | C |

Les cinq entrées de la bibliothèque standard sont corrigées par Go 1.26.12. En novembre, la 07c avait reconstruit l'image pour la même raison.

## Ce qui bloque aujourd'hui (lu)

1. **Mot de passe `proprietaire` d'OpenBao** : perdu, régénéré sur l'hôte le 28/12, pas dans le cluster. `vex-openbao.sh acces_vex` refuse un
   utilisateur existant ; aucun script ne change ce mot de passe.
2. **Mot de passe `poc-vex` de Zot** : même cas.
3. **Client `bao` 2.7.2** : absent. `07b-p2-bao.sh` le reprend de l'image copiée dans Zot (lecture anonyme).
4. **Scan de l'image** : `signer-vex.sh` refuse sans scan signé, et `builds/scan/sample-app` était absent de Zot au 28/12. La rétention de Zot
   (`builds/scan/**`, 14 jours) l'explique sans doute ; non vérifié.
5. **`piece8-signer.sh` ne convient pas à un renouvellement** : `prealables` attend « aucun VEX déjà publié », et `signer` attend à la fin autant
   d'énoncés publiés que le document en compte.

## Prédictions, écrites avant la répétition

Répétition sur l'hôte : Zot 2.1.22 et OpenBao 2.7.4 jetables (le cluster est en 2.7.2), `zot.json` du dépôt, clés et mots de passe jetables,
vrais manifestes, vrais `signer-vex.sh` et `scan-outil`. Aucun secret du PoC n'est lu.

| # | Prédiction |
|---|---|
| RV-1 | Les documents vidés de leurs dates ont les empreintes du 01/12 : `4297ba587b615261` et `77068ed4b59db59c` (**déjà vu** avant ce tableau) |
| RV-2 | `signer-vex.sh verifier` accepte les 5 énoncés face au prédicat à 11 entrées, bien que `GO-2026-5777` y porte maintenant le nom `GHSA-rjr7-jggh-pgcp` |
| RV-3 | Ancien VEX (01/12) publié : le neuf est signé et publié sans `AVIS` ; 2 documents, 10 énoncés vérifiés |
| RV-4 | Témoin : un document pas plus récent que l'ancien donne 5 `AVIS`, sans refus |
| RV-5 | Le vrai Grype 0.104.1 puis `scan-outil predicat` : 5 écartées, dates du document neuf ; un VEX nommé par l'alias seul écarte aussi |
| RV-6 | Avec `GO-2026-6824` : 6 énoncés acceptés face aux 11 entrées ; refusés face à un scan qui ne la contient pas |
| RV-7 | Changer le mot de passe par la racine : l'ancien est refusé, le neuf accepté, politique et durées (900 s) inchangées, clé `vex` inchangée ; aucun mot de passe en clair dans l'audit ni les journaux |
| RV-8 | Remplacer la seule ligne `poc-vex` du fichier de comptes de Zot : l'ancien refusé (401), le neuf accepté, les autres lignes identiques. Redémarrage de Zot nécessaire ou non : **non prédit** |
| RV-9 | Aucun mot de passe ni jeton du banc dans les sorties |

## Résultats, écrits à 2026-12-29T16:51:19Z

[Mesure des binaires](resultats/mesure-binaires.txt) : 37 contrôles, 0 écart. [Répétition](resultats/repetition.txt) : 31 contrôles, 0 écart au
second passage ; 41, 0 écart au troisième, seul gardé (voir le complément). Les symboles avaient déjà été comptés à la main avant le commit des prédictions :
`mesurer.sh` confirme ce relevé, il ne le prédit pas.

| # | Verdict |
|---|---|
| RV-1 | tenue |
| RV-2, RV-3 | tenues : les deux documents signés et publiés à côté de l'ancien, 10 énoncés vérifiés sur chaque digest, aucun avis |
| RV-4 | tenue : 5 avis, sans refus |
| RV-5 | tenue avec la base du 30/11 (5 entrées, pas 11) ; date retenue = document neuf ; l'alias seul suffit ; 4 énoncés n'écartent que 4 entrées |
| RV-6 | tenue |
| RV-7 | tenue ; avec une autre clé `vex`, le script s'arrête avant d'écrire |
| RV-8 | tenue ; **Zot 2.1.22 relit ses comptes sans redémarrer** (vu en 3 s) |
| RV-9 | tenue ; une fuite injectée est vue |

**Changé après le premier passage** (30 contrôles, 0 écart) : `mdp-zot` écrit en place et ne redémarre Zot que s'il ne relit pas le fichier ; témoin de fuite ajouté.

**Non éprouvé** : les étapes `releve`, `bao` et `scan` (elles demandent les VM ; `scan` reprend les commandes de `vex-apres-scan.sh`, qui ont servi), OpenBao 2.7.2
(2.7.4 au banc), `ssh` et `sudo` réels, Grype sur les 11 entrées. L'état actuel de Zot n'est pas connu : les anciens VEX y sont sans doute encore, à lire par `releve`.

## Ce que l'échéance change vraiment (lu dans la principale, puis mesuré : RV-10 à RV-12)

- L'âge de 30 jours n'est jugé que par la porte (`scan.rego`, ligne 147), et seulement pour une entrée **KEV**. Aucune des 11 n'en est une.
- Le scanner et `scan-outil` ne lisent pas cet âge : après le 31/12, les 5 entrées restent marquées « écartées » dans les scans.
- Donc, sans KEV, passer l'échéance **ne bloque rien**. Un VEX peut aussi être renouvelé après. Si une de ces entrées devenait une KEV, la porte refuserait
  l'artefact jusqu'à un VEX neuf suivi d'un scan.
- Renouveler ne rend pas son scan à l'image : c'est l'étape `scan image` qui le fait. Sans elle, le Job complet de la porte refuse l'image.

## Déroulé, si le propriétaire l'accorde

Commande : `mise -C <principale> exec -- bash <chemin absolu>/renouveler.sh <étape>`. `controle` est joué : seul `bao` 2.7.2 manque.

| Ordre | Étape | Écrit où | Secrets lus, jamais affichés |
|---|---|---|---|
| 1 | allumer les trois VM, relancer Alloy, desceller OpenBao | VM | clé de descellement |
| 2 | `releve` | rien ; lit par `sudo` la configuration et les noms de comptes de Zot | clé ssh, mot de passe de `poc-vex` |
| 3 | `bao` | cache de l'hôte | aucun |
| 4 | `mdp-bao` | OpenBao : mot de passe de `proprietaire` | jeton root, mot de passe de `proprietaire` |
| 5 | `mdp-zot` | sc-stockage : une ligne de `/etc/zot/htpasswd` (sudo), copie `.avant-vex` | clé ssh, ligne et mot de passe de `poc-vex` |
| 6 | `scan image`, `scan deb` | Zot, par le scanner ; les Jobs restent dans l'espace `scan` | aucun de l'hôte |
| 7 | `signer`, une fois par document | Zot, `builds/vex/` | mots de passe de `proprietaire` et de `poc-vex` |
| 8 | `scan image`, `scan deb` | Zot ; deux Jobs de plus | aucun de l'hôte |
| 9 | lire les traces dans Loki (dont l'écriture de `auth/userpass/users/proprietaire/password`, attendue une fois), éteindre | VM | compte `auditeur` de Grafana |

Entre 6 et 7 : lire les entrées. Si elles diffèrent des 11 prévues, s'arrêter et le dire. Après 8 : 5 entrées écartées par artefact attendues (6 avec la variante).
Hors des passages planifiés des scans (09:30, 11:15, 13:15 et 15:00 UTC). Ensuite, reporter les deux documents datés dans `07a-sbom-grype/vex/` sur la principale,
sur accord.

## Choix du propriétaire

1. **Documents** : les 5 énoncés tels que validés (`4297ba587b615261`, `77068ed4b59db59c`), ou la variante à 6 avec `GO-2026-6824` (`775d13c0157dbb97`,
   `95bc95876a1a41b5`). Le texte du sixième est un **brouillon de la session, non validé**.
2. **Les cinq entrées de la bibliothèque standard** : aucun énoncé n'est préparé. En novembre, B et C n'avaient pas reçu de VEX.

## À savoir

Les six fiches ont été lues sur `vuln.go.dev` sans accord préalable, alors que la 07d rangeait ce type de requête « sur accord ». Seuls les identifiants publics ont été
envoyés. Aucune autre requête externe.

## Complément après relecture : prédictions écrites à 2026-12-29T16:54:06Z, avant la mesure

La relecture a jugé que « passer l'échéance ne bloque rien » était affirmé sans preuve suffisante. Le code a été relu (aucun calcul de durée sur un VEX dans
`scan-outil`, `scanner.sh`, `entrees-scan.py` ni `kpi.py` ; `_vex_valide` n'a qu'un appelant, la règle KEV). Reste à le mesurer.

| # | Prédiction |
|---|---|
| RV-10 | Un VEX daté du 15/11 (plus de 30 jours), passé par `scan-outil vex`, le vrai Grype et `scan-outil predicat`, écarte encore ses 5 entrées |
| RV-11 | La règle de la porte (`scan.rego`, seuils de `policy-scan.yaml`) appliquée à ce prédicat ne donne **aucun** refus |
| RV-12 | Le même prédicat dont une entrée écartée devient KEV donne le seul refus `scan.kev_without_vex` ; avec le VEX neuf, aucun refus |
| RV-13 | `mdp-zot` refuse d'écrire si la copie `.avant-vex` existe, ou si un Job de scan ou un run Tekton est en cours |
| RV-14 | `releve` refuse sans `ACCORD` (il emploie `sudo` en lecture sur sc-stockage) |

Verdicts, [troisième passage](resultats/repetition.txt) (41 contrôles, 0 écart) :

| # | Verdict |
|---|---|
| RV-10 | tenue : 5 entrées, 5 écartées, avec un VEX du 15/11 |
| RV-11 | tenue : aucun refus de la règle de la porte |
| RV-12 | tenue : KEV et VEX périmé, `scan.kev_without_vex` seul ; KEV et VEX neuf, aucun refus ; témoin KEV sans VEX refusé |
| RV-13 | tenue : quatre refus (Job actif, run en cours, cluster muet, copie présente), fichier de comptes intact à chaque fois |
| RV-14 | tenue |

Portée : la règle `scan.rego` est jouée seule, avec les seuils du dépôt et les dates du scan et de la base ramenées au jour même. Le Job complet de la porte n'est pas joué.
`releve` juge aussi l'âge de la base Grype (3 jours au plus) : une base plus vieille ferait refuser le scan neuf. Les scripts lus à `56b6d199` sont identiques à la
tête de la principale (`git diff` vide sur `07a-sbom-grype` et `zot.json`).

## Opération réelle, 29/12/2026 (accord : « Oui, les 5 énoncés »)

VM allumées à 17:12:51Z, éteintes à 20:55:39Z. Chaque étape a son journal dans `resultats/reel-*`, sans écart.

| Fait | Mesure |
|---|---|
| Mots de passe | `proprietaire` et `poc-vex` changés ; politique, durées, autres comptes et droits inchangés ; Zot non redémarré |
| Avant signature | 11 entrées par artefact, exactement celles prévues, 0 KEV ([relevé](resultats/scans-avant-signature.txt)) |
| VEX de l'image | `builds/vex/sample-app@sha256:7ff011e0…`, daté 17:25:31Z, échéance 28/01/2027 17:25:31Z |
| VEX du deb | `builds/vex/sample-app-deb@sha256:1ed2bcac…`, daté 17:25:39Z, échéance 28/01/2027 17:25:39Z |
| Après signature | 5 entrées écartées par artefact, avec les dates neuves ; 6 sans VEX ([relevé](resultats/scans-apres-signature.txt)) |
| Traces | conformes dans Loki ([comptes](resultats/traces-loki.txt)) |

- **Écart de lecture, expliqué** : 9 lignes de connexion au lieu de 6. Les trois autres sont les révocations de session, écrites par le journal du serveur. Le filtre a
  été corrigé après cette première lecture.
- **Base Grype** : 28/12 avant la signature, 29/12 après. Les entrées sont les mêmes.
- **Scan de l'image** : il est de nouveau dans Zot, le Job complet de la porte n'a pas été rejoué.
- **Reste dans le cluster** : quatre Jobs `scan-sample-app-*vex-*` ; les deux anciens VEX, toujours publiés, remplacés par les neufs. La copie `.avant-vex` a été retirée.
- **Reporté sur la principale** (« Oui ») : les deux documents datés de [signes/](signes/), commit local `928a85e9`, non poussé. L'ADR 0004, les README des 07c et
  07d et `20-kpi/releve-zot.sh` citaient encore les anciens référents : corrigés par `ca9ffcf8` (« Oui »), local. `releve-zot.sh` attend maintenant 2 VEX par artefact, essayé face à un
  faux Zot seulement. `docs/03` et le README de la 07a disent encore « à renouveler avant le 31/12 » : non touchés.
