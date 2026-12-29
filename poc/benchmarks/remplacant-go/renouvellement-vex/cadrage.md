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
