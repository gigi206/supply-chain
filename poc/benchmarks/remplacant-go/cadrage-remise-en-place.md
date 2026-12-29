# Remise en place des entrées perdues du rejeu de zéro : préparation à sec

Accord du propriétaire (2026-12-28), verbatim : « Oui, prépare à sec la remise en place des fichiers perdus ».
Portée annoncée dans la question : chercher une source pour chaque fichier perdu et écrire le script qui les remet, avec contrôle
des empreintes ; ni allumage des VM, ni téléchargement. La remise réelle n'est pas accordée.
Constat de départ : [cadrage-bascule.md](cadrage-bascule.md), section « Constat hors bascule ».

## Relevés (déjà mesurés, ce ne sont pas des prédictions)

Outil : [banc/entrees_rejeu.py](banc/entrees_rejeu.py), sur la principale `d89e91ab` : 58 scripts, 306 chemins absents ou vidés,
presque tous des dossiers de travail que les scripts recréent. Il ne voit pas les chemins composés à l'exécution ; les étapes
`entree` et `garder`, jouées dans [cadrage-bascule.md](cadrage-bascule.md), couvrent ceux des briques 05, 06 et 07d.

**Indice sur la cause.** Dans les dossiers modifiés le 11/12 entre 00:10 et 00:50 (heure de Paris), il ne reste que des fichiers à
extension de texte (`txt`, `json`, `md`, `sh`, `log`, `yaml`, `out`, `yml`, `xml`, `tsv`…, à quelques unités près). Les fichiers
sans extension, `go`, `tar`, `mod` ou `js` ont disparu. Cela ressemble à un nettoyage qui gardait les relevés. Aucune commande
retrouvée dans les sessions ne l'explique : **cause non établie**.

### A. Lues après le démontage, jamais retéléchargées par le rejeu

Aucun script ne les contrôle avant le démontage : le rejeu effacerait les VM, puis s'arrêterait.

| Entrée (sous `~/.cache/supply-chain-poc`) | Lecteur | Empreinte attendue | Source trouvée |
|---|---|---|---|
| `08/telechargements/debian/debian-13-generic-amd64-20261026-2643.qcow2` | `vm.sh creer` | SHA512 `5bd891c6…` (`vm.sh`) | amont `cloud.debian.org`, 438 894 592 octets |
| `08/telechargements/cilium/` : chart et deux archives, `sums.txt` | `rke2.sh installer`, `cilium.sh` | chart `505abff8…` (`cilium.sh`), archives `7d5d82c8…` et `01fbcd54…` (`cilium-telecharger.log`) | amont `quay.io`, 280 Mo |
| `w/b04-1.26.11/app-layout` : trois blobs et `oci-layout` | `stockage.sh depot`, `construction.sh` | manifeste `f5e6bcb0…` | hôte : `08/travail/buildkit/app-layout` |
| `w/b03/canon/deps` | `voie-d.sh`, `construction.sh` | arbre `51ccd096…` | hôte : `08/travail/voie-d/entrees/deps` |
| `w/b03/canon/source` | `voie-d.sh` | arbre `24e5e080…` avec `web/dist` | hôte : `08/travail/voie-d/entrees/src` |
| `w/b03/build-apres/web/dist` | `voie-d.sh`, `construction.sh` | arbre `f6e8170f…` | hôte : `08/travail/voie-d/entrees/src/web/dist` |
| `07a/secrets/openbao-proprietaire.password` | « 07b (accès VEX) » | aucune (secret) | **aucune** : à générer de nouveau |

### B. Contrôlées avant le démontage, sous `DISTRO=rke2` seulement (voir « Garde absente par défaut »)

| Entrée | Empreinte attendue | Source trouvée |
|---|---|---|
| graine `08/telechargements/oci/graines/builds/builders/sbuild-debian13` | manifeste `627a3614…`, `.sig` `c940f809…`, `.att` `dd970e4b…` | **Zot seulement**, non confirmée (VM éteintes lors du relevé) ; 985 Mo |
| `05/rejeu-entrees/m4a-05/layout-1` : blobs et `oci-layout` | manifeste `41c639b7…` | hôte : `08/travail/m5b-8-artefact-05/layout-temoin` |
| `05/rejeu-entrees/m1bt-20-05/banc-digest-o`, `-b` | `sha256:70f8c412…`, `sha256:6de899ac…` | valeurs dans git (`m1b-pipeline.sh`) |

### C. Absentes, mais refaites par le rejeu

- Tekton, TSA, Kata, Kyverno, `conforma-policy` et images amont copiées par `miroir()` : chaque script les
  retélécharge, avec empreinte ou digest épinglé. Le rejeu dépend de l'amont pour toutes : non contrôlé ici, sauf Cilium et Debian.
- `03/f2/*` : refait par `prefetch.sh`. Les 45 chemins Nix de l'image d'outils sont encore dans le magasin, mais leurs racines
  (`03/f2/racines`) sont perdues : un ramasse-miettes de Nix les effacerait et l'étape, lancée hors réseau, échouerait après le
  démontage. Le script repose ces trois racines.
- Ligne htpasswd de `poc-vex` : absente, `stockage.sh` continue sans créer le compte ; plus aucun VEX ne pourrait être publié.

### D. Absentes, sans lecteur dans le rejeu

`07a/outil/scan-outil`, `07a/bao-2.7.2/bao`, `07a/g0`, `05/m2/mock.tar.gz`, `05/sante/rocky.key`, `05/tekton-v1.15.5-source` :
lues par des mesures passées ou par l'étape `essai` de `vex-openbao.sh`. `bao` sert aussi à signer un VEX (`piece8-signer.sh`).

### Intactes, contrôlées par empreinte

`06/rejeu-entrees`, archive Go de la 10, archives de la 08b, de la 19 et de la 19b, `packaging`, arbre et chaîne Go de Kyverno.

### Requêtes faites pendant le relevé

En-têtes seulement, aucun fichier téléchargé : image Debian sur `cloud.debian.org` (200, taille ci-dessus) et trois digests de
Cilium sur `quay.io` (tous servis).

## Constat à part : les VEX en service

Dans le cluster actuel aussi, les mots de passe de `proprietaire` (OpenBao) et de `poc-vex` (Zot) sont perdus, avec le client `bao`.
Or les VEX de l'image `f5e6bcb0` et du deb `17cc214b` échoient le **2026-12-31 vers 20:09Z**. Dans cet état, ils ne peuvent pas être
signés de nouveau sans refaire ces accès avec la racine d'OpenBao. L'ADR 0004 réserve cette décision au propriétaire.

## Script prévu : `banc/remise_en_place.sh`

- `controle` : lecture seule, chaque entrée de A et B ; code 0 seulement si tout est présent et conforme.
- `hote` : remises depuis l'hôte (app-layout, trois arbres, M4a, `banc-digest`, racines Nix). Ni VM ni réseau.
- `zot` : graine, lecture anonyme ; requête d'en-têtes d'abord ; copie dans un dossier voisin, contrôle, puis renommage.
- `amont` : image Debian et archives Cilium ; `cilium.sh telecharger` joué dans un clone jetable, puis comparaison aux empreintes.
- `secrets` : deux mots de passe neufs et la ligne htpasswd, jamais affichés. Utiles au prochain rejeu, sans effet sur le cluster actuel.

Règles : rien n'est écrasé (un fichier présent et différent arrête l'étape) ; toute étape qui écrit dans le vrai cache exige
`ACCORD` ; les empreintes ne se remplacent que hors du vrai cache.

Les sources de l'hôte sont dans `08/travail`, que `vm.sh detruire` efface et que `voie-d.sh compiler` vide : l'étape `hote` passe
avant tout le reste.

## Prédictions, écrites avant l'écriture du script et la répétition

- **RP-1** : `controle` sur le vrai cache rend un code non nul et nomme exactement les entrées de A et B, sans rien écrire.
- **RP-2** : `hote` dans un cache jetable remet les trois arbres, l'image et M4a ; les vraies fonctions du rejeu les acceptent :
  début de `voie-d.sh compiler` (trois arbres et tar `3ab76623…`), arbres de `construction.sh`, `oras manifest fetch` sur
  `app-layout`.
- **RP-3** : `m5b-rejeu.sh entree` passe sur ce cache avec **zéro** contrôle neutralisé (BA-12 en avait deux).
- **RP-4** : `zot` depuis un Zot jetable et une graine fabriquée : copie acceptée par la vraie `graine_disposition()` ; un digest
  absent du registre arrête l'étape sans rien laisser dans le cache.
- **RP-5** : `amont`, depuis un serveur local et un fichier fabriqué : fichier conforme posé, fichier altéré refusé et non posé.
- **RP-6** : `secrets` : fichiers en 0600, formes acceptées par les vrais contrôles (`stockage.sh`, `lire_mdp` de `vex-openbao.sh`),
  aucune valeur dans la sortie, second passage refusé.
- **RP-7** : un second passage de `hote` ne change rien ; un fichier altéré l'arrête et n'est pas écrasé ; sans `ACCORD`, le vrai
  cache est refusé.
- **RP-8** : le vrai cache et la principale sont inchangés après la répétition.

Hors de portée à sec : présence de la graine dans le vrai Zot, téléchargement réel de Debian et de Cilium, rejeu de zéro complet.
Si Zot n'a plus la graine, aucun repli n'est décidé.

## Résultats de la répétition

Banc : [banc/remise_repetition.sh](banc/remise_repetition.sh) ; journal du dernier passage :
[resultats/remise-repetition.txt](resultats/remise-repetition.txt), 2026-12-28T21:54:13Z à 21:54:23Z, principale `11979e6a`
(relevé identique à celui de `d89e91ab`). **53 contrôles, 0 écart.** Quatre passages ont précédé :

| Passage | Contrôles | Écarts | Ajouté ensuite |
|---|---|---|---|
| 1 | 30 | 0 | source altérée, cache complet, image Debian retirée |
| 2 | 33 | 0 | `zot` refuse la graine tant que A est incomplet (script changé) |
| 3 | 34 | 0 | après relecture : vraie `rejeu-bloc.sh entree` sans puis avec graine, 16 valeurs en dur relues dans la principale, Zot injoignable distingué de graine absente (script changé) |
| 4 | 53 | 3 | banc corrigé : mauvais journal cité pour `.sig` et `.att`, variable du banc écrasée ; en-tête du script corrigé |

| Prédiction | Verdict | Mesure |
|---|---|---|
| RP-1 | tenue, à compléter | code 1 ; les 10 lignes de A et les 4 de B sont absentes ou différentes ; 2 lignes de C le sont aussi (racines Nix, htpasswd de `poc-vex`), que la prédiction n'annonçait pas |
| RP-2 | tenue | trois arbres et tar `3ab76623…` acceptés par le texte de `voie-d.sh compiler`, deux arbres par celui de `construction.sh`, image recopiée par `oras` |
| RP-3 | tenue | `m5b-rejeu.sh entree` : code 0, 0 KO, aucun contrôle neutralisé ; dossier de travail et clé jetables (la vraie clé n'est vérifiée que par `test -s`) |
| RP-4 | tenue | graine fabriquée de 8 Mo, Zot jetable en TLS ; digest absent et `.att` inattendu refusés, rien de posé |
| RP-5 | tenue | fichiers fabriqués, serveur local ; empreinte différente : rien de posé |
| RP-6 | tenue | formes acceptées par `lire_mdp` et `stockage.sh`, aucune valeur dans la sortie, second passage refusé |
| RP-7 | tenue | second passage sans effet, fichier altéré gardé et étape arrêtée, vrai cache refusé sans `ACCORD` |
| RP-8 | tenue | vrai cache et principale inchangés |

**Pas éprouvé** : `hote` sur le vrai cache (jouée sur une copie) ; la graine dans le vrai Zot ; les téléchargements réels ; le passage par `cilium.sh telecharger` dans un clone (seule
la suite, comparaison et pose, a été jouée) ; un rejeu de zéro.

**Effet hors du cache jetable** : chaque passage a laissé trois liens dans `/nix/var/nix/gcroots/auto`, quinze en tout, qui pointent
vers des dossiers effacés. Ils ne protègent plus rien. Ils appartiennent à root : laissés en place.

## Ce que la remise réelle demanderait

Dans cet ordre :

| Étape | Écrit | Demande | Taille |
|---|---|---|---|
| 1. `hote` | 25 fichiers et 2 valeurs dans le vrai cache, 3 racines Nix | ni VM ni réseau | environ 3 Mo |
| 2. `amont` | image Debian, trois archives de Cilium et `sums.txt` | téléchargements depuis `cloud.debian.org` et `quay.io` | environ 720 Mo |
| 3. `secrets` | trois fichiers en 0600 | accord nommé : deux mots de passe neufs | — |
| 4. `zot` | graine, `.sig`, `.att` | VM allumées, lecture anonyme de Zot | 985 Mo |

**La graine en dernier.** `hote` remet deux des trois entrées contrôlées avant le démontage (M4a et `banc-digest`). La graine
absente reste alors le seul arrêt relevé avant `vm.sh detruire`, sous `DISTRO=rke2` ; il a été joué dans un clone (`rejeu-bloc.sh entree`). La remettre avant l'image Debian ou les autres entrées de A
laisserait un rejeu détruire les VM, puis s'arrêter. Le script le refuse.

**Garde absente par défaut** (*lu*, non joué : une erreur du banc détruirait les VM). Les contrôles de B ne tournent que si
`DISTRO=rke2` et `RESEAU=cilium` (`rejeu.sh`, l. 139 à 164). Or `distro.sh` prend `k3s` par défaut, et `mise.toml` ne pose pas la
variable. `mise run confiance:rejeu` lancé sans `DISTRO=rke2` irait donc droit à `vm.sh detruire`, aujourd'hui comme après la remise,
puis s'arrêterait sur l'image Debian absente. `mise run confiance:vm -- detruire` ne contrôle rien non plus.

Chaque étape demande son accord. L'étape `hote` passe d'abord : ses sources sont dans `08/travail`, que le démontage efface. Ensuite, `controle` doit rendre le
code 0 avant tout rejeu de zéro. `controle` n'est pas appelé par `rejeu.sh` : l'y brancher serait un changement de la principale,
non fait et non décidé. Cela fermerait aussi le défaut d'ordre constaté (image Debian contrôlée après le démontage).

## Étape `hote` faite dans le vrai cache

2026-12-28T21:58:44Z, sur « Oui, remets-les ». Journal : [resultats/remise-hote.txt](resultats/remise-hote.txt).

- 25 fichiers, 2 valeurs et 3 racines Nix remis ; arbres et layouts relus conformes ; les 863 fichiers déjà présents dans `w/b03`,
  `w/b04-1.26.11` et `05/rejeu-entrees` sont inchangés (sha256 avant et après).
- `controle` rend encore le code 1 : **8 lignes manquent**, contre 16 avant. Ce sont l'image Debian, les quatre lignes de Cilium, le mot de
  passe de `proprietaire`, la graine et la ligne htpasswd de `poc-vex`. Étapes `amont`, `secrets` et `zot` : non faites, sans accord.
- Le rejeu de zéro reste injouable. Sous `DISTRO=rke2`, l'absence de la graine est désormais le seul arrêt relevé avant la destruction des VM.
- `remise_repetition.sh` décrit le cache d'avant la remise : rejouée maintenant, RP-1 y serait en écart et RP-2 n'aurait plus rien à remettre.

## Étape `amont` faite dans le vrai cache

2026-12-28T22:01:33Z à 22:02:04Z, sur « Oui, télécharge-les ». Journal : [resultats/remise-amont.txt](resultats/remise-amont.txt).

- Image Debian posée, sha512 conforme. Cilium : signatures du chart et des deux images vérifiées par `cilium.sh telecharger` dans un clone
  jetable, deux témoins refusés, puis trois archives aux empreintes attendues et `sums.txt`.
- Le téléchargement réel et le passage par `cilium.sh`, notés « pas éprouvés » plus haut, le sont donc.
- `controle` : **3 lignes manquent** : le mot de passe de `proprietaire`, la ligne htpasswd de `poc-vex` et la graine. Étapes `secrets` et `zot` :
  non faites, sans accord. Le rejeu de zéro reste injouable.

## Étape `secrets` faite dans le vrai cache

2026-12-28T22:06:18Z, sur « Ok ». Journal : [resultats/remise-secrets.txt](resultats/remise-secrets.txt), sans aucune valeur.

- Trois fichiers neufs en 0600 dans `07a/secrets` (0700). Le cluster en service garde les anciennes valeurs : ces fichiers n'y ouvrent rien
  avant un rejeu ou un changement des deux comptes.
- `controle` : **1 ligne manque**, la graine (étape `zot`, VM allumées, non faite). Le rejeu de zéro reste injouable.

## Étape `zot` faite : toutes les entrées relevées sont remises

2026-12-28T22:13:03Z (allumage) à 22:13:58Z (extinction), sur « Oui, copie la graine ». Journal :
[resultats/remise-zot.txt](resultats/remise-zot.txt).

- `sc-stockage` allumée seule ; Zot répond en 16 s. Les deux dépôts servent la graine, `.sig` et `.att` ; copie depuis
  `plateforme/graines/sbuild-debian13`, conforme. Rien d'écrit dans Zot ni dans le cluster.
- `controle` : **code 0, plus aucune ligne manquante**. *Précisé depuis : vrai sous `DISTRO=rke2` ; sous `k3s`, les
  deux archives de `08/telechargements/k3s` manquent. **Corrigé ensuite : même sous `rke2`, il manque les archives Grype et Syft de
  `07a/telechargements`**, que « 07a (G2) » relit sans les retélécharger ; ce relevé les disait retéléchargées, à tort. Le rejeu reste injouable* ([cadrage-garde-rejeu.md](cadrage-garde-rejeu.md)).
- Deux gardes du rejeu, jouées depuis un clone jetable sur le vrai cache : `m5b-rejeu.sh entree` 25 OK, `rejeu-bloc.sh entree` 43 OK, 0 KO.
  La clé des tâches y était jetable (seule sa présence est testée). `rejeu-entrees.sh garder` n'a pas été rejouée.

**Réserves.** Le rejeu de zéro lui-même n'a pas été rejoué : le relevé est statique et peut avoir manqué une entrée. La cause des pertes
reste inconnue : elles peuvent se reproduire, donc jouer `controle` juste avant tout rejeu. Et l'arrêt dû à la graine absente a disparu :
**plus rien n'empêche un rejeu lancé par erreur de détruire les VM**, avec ou sans `DISTRO=rke2` (sous `rke2`, il exige encore `TAG_07D` et
`ACCORD`).

## Archives de Grype et de Syft remises (29/12/2026)

2026-12-29T06:46:45Z à 06:46:55Z, sur « Oui, télécharge-les ». Script : [banc/remise_grype_syft.sh](banc/remise_grype_syft.sh), journal :
[resultats/remise-grype-syft.txt](resultats/remise-grype-syft.txt).

- Huit fichiers des releases d'Anchore téléchargés dans un dossier à part, vérifiés, puis six rangés dans `07a/telechargements` ; les deux
  `checksums.txt` étaient encore là, identiques, et n'ont pas été remplacés.
- Empreintes des archives égales aux épingles de `plateforme.sh` ; signature sans clé des `checksums.txt` vérifiée (workflow `release.yaml`
  de chaque dépôt) ; deux témoins refusés par archive (autre identité, fichier altéré). Binaires égaux à ceux de mise, comme `g2_image` l'exige.
- `entrees-hote.sh`, en place dans la principale : **0 écart sous `rke2`** (36 entrées, 38 avec la VSA et la 09), code 0. Sous `k3s`, les deux
  archives k3s manquent toujours : `rejeu.sh` s'arrête avant la destruction.

**Ce que cela change.** Aucune entrée manquante connue sous `rke2` : le rejeu n'y est plus bloqué par un fichier, mais il n'a pas été joué, et les
réserves de [cadrage-garde-rejeu.md](cadrage-garde-rejeu.md) restent (outils de mise, réseau, oubli possible). La garde ne l'arrête donc plus : un
lancement sous `rke2` détruirait les VM ; il exige encore `TAG_07D` et `ACCORD`.
