# Étape 9 : rejeu de la 10 sur le deb 1.0.0-4 `17cc214b`, prédictions (écrites à 2026-11-30T21:36:23Z, avant tout lancement)

**Origine.** Étape 9 de la [carte de Go amont](../README.md) (rejeu de la 10 sur le deb, VSA). Modèle : ligne 11 de la révision
1.0.0-2 de la 06 (`s6b.sh`, 16/11). Relevé à sec du 30/11 consigné dans le README (additif de 21:29:56Z) ; mesure de la racine :
[e9-racine-sec.log](e9-racine-sec.log), tout OK.

**Choix du propriétaire** (« Je valide les trois », verbatim, message à 21:34:54Z), à la question « Valides-tu les trois choix
recommandés (c8945ca4, Go 1.26.10 à côté, relevé de la VM) ? » :
- **Invocation retenue : `c8945ca4-2fe4-47f8-8555-8e0d485aeb7a`**, provenance de PipelineRun la plus récente de `17cc214b`
  (rattrapage de R6, fin 2026-11-27T16:13:44Z). La porte du 27/11 (16:03:34Z) ne l'a pas jugée : elle l'a précédée. Le rebuild
  est possible à partir du 2026-11-28T16:13:44Z.
- **go1.26.10 installé à part dans la VM** (`/opt`), `/usr/local/go` restant en go1.26.11 pour le rejeu de l'image `f5e6bcb0`.
  Les copies de `verifier_deb.py`, `rebuild_deb.sh` et `vsa_deb.py` liront ce chemin. Installation : sudo dans la VM, accord nommé.
- **Relevé de la VM en lecture** (ssh, sans sudo).

## Pas 1 : démarrage et relevé de la VM

[`rejeu-go-releve.sh`](../rejeu-go-releve.sh), deux étapes. `sc-replay` est arrêtée et le réseau libvirt `supply-chain-replay`
inactif (`virsh list --all` et `net-list --all`, lus à 21:35Z) : les démarrer est une action, sur accord nommé.

| Id | Mesure | Attendu | Confiance |
|---|---|---|---|
| D1 | `demarrer` | réseau actif, VM `en cours d'exécution`, ssh joignable avec la clé d'hôte du dossier du domaine ; autostart désactivé ; les trois autres VM du PoC gardent leur id | Haute pour le démarrage ; moyenne pour la clé d'hôte (VM non relevée depuis le 25/11) |
| V1 | système | Debian GNU/Linux 13 (trixie), compte `replay` | Haute |
| V2 | chroot de la 06 | `/home/replay/s6b/trixie-amd64.tar` présent, sha256 `aec1c7a9…` (verifier du 16/11) ; `trixie-amd64-go.tar` absent | Moyenne (rien ne l'a effacé à ma connaissance, non relu depuis le 16/11) |
| V3 | outils | GNU tar 1.35, gpgv présent, Python 3.13 | Moyenne (tar 1.35 : version de trixie, celle de l'hôte et de la racine) |
| V4 | Go | `/usr/local/go` en go1.26.11 (R2 du 25/11) ; aucun go1.26.10 | Haute |
| V5 | paquets | `mmdebstrap=1.5.7-1+deb13u1`, `sbuild` et `libsbuild-perl=0.89.3+deb13u4`, `uidmap=1:4.17.4-2` (épinglés le 12/11), installés | Haute |
| V6 | espaces de noms | `unshare -r` donne l'uid 0 ; `unshare -rn` : 1 interface (lo) ; subuid et subgid de `replay` présents | Haute |
| V7 | disque | assez pour la suite : au moins 3 Go libres sous `/home/replay` et `/var/tmp` (racine avec Go 697 Mo, transport environ 400 Mo, build) | Moyenne (non relevé depuis le 16/11 ; disque de 20 Go) |
| V8 | clé du domaine | 3 fichiers présents, non lus | Haute |
| V9 | réseau | une interface hors lo, porteuse 1 | Haute |

**Règle d'arrêt** : si V2 manque (chroot absent ou autre sha256), l'étape `chroot` de `s6b.sh` est à rejouer dans la copie,
avec une sortie vers snapshot.debian.org : choix et accord à part. Si V7 ne tient pas, rien n'est lancé.

**Ensuite, à écrire d'après ce relevé** : la copie `rejeu-go-4.sh` (étapes `go_domaine` sous sudo, `racine` sans sudo sous
`unshare -r`, `transporter`, `verifier`, `repetition`, `rebuild`, `vsa`, `pousser_vsa`, `lire_vsa`), les copies des trois scripts
du domaine, la politique neuve à approuver, et les prédictions de chaque pas.

## Pas 1 : résultats (écrits à 2026-11-30T21:39:13Z)

Accord « J'autorise » (message à 21:38:20Z), à « Autorises-tu le démarrage de sc-replay et de son réseau, puis
le relevé ? ».
- **D1** ([journal](e9-demarrer.log), 21:38:22Z à 21:38:36Z) : réseau `supply-chain-replay` et VM démarrés, ssh joignable 12 s
  après avec la clé d'hôte attendue, autostart désactivé, ids des trois autres VM inchangés. **Tenue.** La ligne « Once: » vient
  d'un second champ `Autostart` de `virsh dominfo`, que l'`awk` du script attrape aussi : sans effet.
- **V1 à V9** ([journal](e9-releve.log), 21:38:39Z à 21:38:43Z, sans sudo, rien écrit) :
  - V1 : trixie, noyau 6.12.118, 4 vCPU, 5 931 Mi, compte `replay`. **Tenue.**
  - **V2 : chroot `/home/replay/s6b/trixie-amd64.tar` présent, sha256 `aec1c7a9…`** (daté du 12/11), `trixie-amd64-go.tar`
    absent. **Tenue** : pas de sortie vers snapshot.debian.org. Restent aussi `r3`, `r4`, `r5` et `/var/tmp/s6b-r4` du 16/11 :
    le transport et `transporter_r4` les vident (en root pour le second).
  - **V3 : écart.** GNU tar 1.35 (paquet `1.35+dfsg-3.1`) et Python 3.13.5 comme prédit, gzip 1.13 (1.14 sur l'hôte), mais
    **`gpgv` absent** (`dpkg-query` : `un`). Apt de trixie vérifie avec `sqv`. `sqv` 1.3.0 de la VM vérifie une signature
    détachée (`--signature-file`, aide relevée le 12/11 dans [s6b-sqv.log](../../06-deb-sbuild/resultats/s6b-sqv.log)) : la
    signature de l'archive Go sera vérifiée par `sqv`, sans rien installer. Qu'il accepte la clé de Google n'est pas mesuré.
  - V4 : go1.26.11 dans `/usr/local/go`, `/opt` vide, aucun go1.26.10. **Tenue.**
  - V5 : les quatre paquets épinglés installés aux versions du 12/11, `dpkg-dev` 1.22.22. **Tenue.**
  - V6 : `unshare -r` donne l'uid 0, `unshare -rn` une interface ; subuid et subgid présents. **Tenue.**
  - V7 : 12 002 Mo libres sur 19 953 (une seule partition, `/`). **Tenue.**
  - V8 : les trois fichiers de la clé du domaine présents, non lus. **Tenue.** V9 : `enp1s0`, porteuse 1. **Tenue.**

**Pas 1 : fait, un écart (V3, `gpgv` absent, remplacé par `sqv`).** La VM reste démarrée pour la suite. Suite : copie
`rejeu-go-4.sh`, copies des scripts du domaine et politique neuve, écrites à sec ; installation de go1.26.10 sur accord nommé.

## Pas 2 à 11 : copie, politique et prédictions (écrites à 2026-11-30T21:43:51Z, avant tout lancement)

**Écrit à sec, rien lancé :**
- [`rejeu-go-4.sh`](../rejeu-go-4.sh) : en-tête, constantes et deux étapes neuves (`go_domaine`, `racine`), puis les fonctions de
  `s6b.sh` l. 504 à 804 reprises par [`rejeu-go-4-copie.py`](../rejeu-go-4-copie.py) (liste des remplacements, chacun exigé
  présent), puis l'aiguillage (journal `e9-<étape>.log` refusé s'il existe). Écart à la 06, archivé : [e9-copie.diff](e9-copie.diff)
  (47 lignes de chaque côté) : chemins de la 07d, journaux `e9-*`, chroot `trixie-amd64-go.tar` pour `verifier`, aucun `rm` sur
  une expansion de variable (fonction `vider`, chemins littéraux sous `~/.cache/supply-chain-poc/07d/e9`), et l'essai de VSA
  à 2 refus au lieu de 3 (le délai de 24 h est écoulé) avec contrôle de go1.26.10. Les dossiers de la VM restent ceux de la 06
  (`/home/replay/s6b/r3`, `r4`, `r5`) : les scripts du domaine les fixent.
- [`rejeu/`](../rejeu/) : `verifier_deb.py`, `rebuild_deb.sh` et `vsa_deb.py` copiés de la 06 ; seuls changent le chemin de Go
  (`/opt/go1.26.10/go`) et, pour `rebuild_deb.sh`, le chroot (`trixie-amd64-go.tar`), plus une ligne de commentaire.
- [`rejeu/politique-replay-deb-go.md`](../rejeu/politique-replay-deb-go.md) : **politique neuve, à ton approbation**. Copie de
  celle du 16/11 (`2d366066`, sha256 `30ee17ec…`) ; changent l'introduction, la section 3 (Go amont ajouté au chroot dans le
  domaine, sha256 de go.dev et signature par `sqv`, empreintes versionnées ; égalité de couche), les outils du domaine (Go
  d'`outils-prefetch` à part), la section 4 bis, deux limites et les versions. Sections 1, 2, 4, 5 et 6 inchangées. Elle passe
  la garde d'`etape_vsa` (aucune mention de projet).

| Id | Étape | Accord | Attendu | Confiance |
|---|---|---|---|---|
| P2 | `go_domaine` | **sudo dans la VM** | sha256 `ccfe7ae8…` sur l'hôte et dans la VM ; `/opt/go1.26.10/go` en go1.26.10 ; `/usr/local/go` toujours go1.26.11 ; bilan OK | Haute |
| P3 | `racine` | ssh, sans sudo | sha256 `9849f4e0…` ; **`sqv` code 0, empreinte de Google** (primaire `EB4C1BFD…` ou sous-clé `0E225917…`) ; chroot sans Go `aec1c7a9` ; avec Go **`6e91a3c7…`** ; couche **`afb00709…`** ; bilan OK | Haute pour la racine (même `tar` 1.35 que l'hôte, mesure à sec) ; **moyenne pour `sqv`** (jamais essayé sur cette clé) |
| P4 | `transporter` | ssh | sujet et `.att` copiés ; **6 bundles** ; 7 entrées lues (`construire-deb` `fc29f221`, `preparer-deb` `588617b8`, `outils-prefetch` `68e0ae70`, fermeture `e47f8719`, sources `50dc73f7`, packaging `d4b7f14c`, et le manifeste seul de `627a3614`) ; bundle git ; taille relevée | Haute |
| P5 | `verifier` | ssh | **6 bundles vérifiés sur 6**, provenance `c8945ca4` extraite ; section 1 OK ; 8 entrées déclarées, digests recalculés égaux ; commit `6391fd43` présent ; 15 lignes clés présentes ; **`go1.26.10 ; toolchain du domaine : go1.26.10`** ; **couche du chroot `afb00709…` égale** ; `finishedOn` 2026-11-27T16:13:44Z ; 0 KO | Haute |
| P6 | `repetition` (lien établi, non comptée) | sudo (systemd-run) | `PASSED` : deb `b87f58bd…`, manifeste reconstruit `17cc214b…`, vendor en go1.26.10 ; durée du sbuild relevée | Haute pour `PASSED` ; durée : entre 300 et 1 500 s (891 s dans le pod Kata de R2, 4 vCPU ici) |
| P7 | `rebuild` (lien coupé) | sudo, virsh | `ATTENTE_HORS_LIGNE` fixée après P6 (au moins le double de sa durée, 1 200 s au moins) ; sortie de la VM inchangée, fini avant le rétablissement, `PASSED` | Haute |
| P8 | `vsa_essai` | ssh | 2 KO (lien établi au départ et à la fin), délai OK, `go1.26.10` dans `verifier.version`, aucun énoncé, clé présente | Haute |
| P9 | `vsa` | **après poussée de HEAD** (politique figée par un commit poussé) | VSA `PASSED`, sujet `17cc214b`, `inputAttestations` = bundle de `c8945ca4`, `POC_REPLAY_BIT_IDENTIQUE`, signée par la clé du domaine et revérifiée | Haute |
| P10 | `pousser_vsa` | **push de VSA, accord nommé** | manifeste poussé par digest dans `builds/vsa/sample-app-deb` (compte `poc-replay`) ; referrers et étiquettes de `builds/sample-app-deb` inchangés | Haute |
| P11 | `lire_vsa` | lecture anonyme | VSA acceptée par la clé du domaine seule, provenance par celle de Chains seule ; aucune connexion hors de Zot | Haute |

**Après P11, prédictions à écrire avant chacun** : porte de `17cc214b` rejouée (`porte-go-4.sh`, un Job : accord ; VSA `1/1`
attendue, scan présent depuis R8) ; `releve-zot.sh` (le cas VSA de `17cc214b` passe de 0 à 1) ; trace du push dans Loki, lue
par l'auditeur dans Grafana comme le 25/11.

**Réserve de clôture** (README, tri des lecteurs du 27/11) : un rejeu de zéro reconstruirait encore l'ancienne chaîne (`60f25f5c`)
et y remettrait scan, fraîcheur et VSA. Elle n'est pas traitée par l'étape 9 ; elle reste écrite pour la clôture.

**Additif (note de 2026-11-30T21:47:30Z), avant tout lancement, sur avis du conseiller.** Rien n'est réécrit plus haut ; ces points remplacent
ce qu'ils contredisent.
- **Ordre** : `repetition`, puis `vsa_essai`, puis `rebuild` (P8 avant P7). `rebuild` vide `r4` et y écrit un résultat lien coupé :
  l'essai lu après trouverait 0 KO et écrirait un énoncé. L'aiguillage et l'en-tête du script suivent cet ordre.
- **Clé de Google pour `sqv`** : `google.gpg` est une keybox de GnuPG (`file`), lisible par `gpgv` sur l'hôte, pas par `sqv`.
  La copie transporte `google.asc` (même clé en armure, sha256 `54dea5f6…` ; ses empreintes, lues par `gpg --show-keys`,
  comprennent la primaire `EB4C1BFD…` et la sous-clé `0E225917…`). Que `sqv` accepte cette clé reste **non mesuré** : c'est P3
  qui le dira. **Règle d'arrêt de P3** : si `sqv` refuse, rien n'est construit ; choix au propriétaire entre installer `gpgv`
  dans la VM (accord) et le sha256 seul avec réserve. La politique est à approuver **sur le fond** maintenant, et ne sera figée
  (commit poussé) qu'après P3, puisqu'elle nomme `sqv`.
- **Signature de go1.26.10** : le 03/11, seul son sha256 a été vérifié, et son `.asc` n'est pas sur l'hôte. La règle du
  propriétaire demande la signature quand elle existe. Étape neuve **`asc_domaine`** (P1b, **téléchargement**, accord nommé) :
  `https://dl.google.com/go/go1.26.10.linux-amd64.tar.gz.asc`, comme `asc-emetteur.sh`, refus si le fichier existe ; vérifiée
  sur l'hôte par `gpgv` (clé de Google). Attendu : code HTTP 200, `VALIDSIG` d'une empreinte de la clé de Google (sous-clé
  `0E225917…` probable, celle de go1.26.11 ; confiance moyenne). `go_domaine` exige ensuite cette signature sur l'hôte, puis la
  revérifie dans la VM par `sqv`, donc **après P3**.
- **Ordre complet** : P1b `asc_domaine`, P3 `racine`, P2 `go_domaine`, P4 `transporter`, P5 `verifier`, P6 `repetition`,
  P8 `vsa_essai`, P7 `rebuild`, puis poussée, P9 `vsa`, P10 `pousser_vsa`, P11 `lire_vsa`.
- **Pas longs** : `repetition` et `rebuild` dépasseront les 10 minutes d'une commande au premier plan ; ils sont lancés en
  arrière-plan. Si `rebuild` est interrompu lien coupé, le lien est rétabli à la main par
  `virsh -c qemu:///system domif-setlink sc-replay <interface> up` (interface lue par `virsh domiflist sc-replay`, réseau
  `supply-chain-replay`), puis contrôlé par `virsh domif-getlink`.
- **Politique, section 6** : la phrase « il vient après S5b » (périmée pour la 07d) est remplacée ; la ligne de versions le dit.
  sha256 du fichier écrit : `b7d9e35f…`, appelé à changer si tu demandes des retouches.
- **P5** : `preparer-deb` `588617b8` est celle du verifier du 16/11 (`s6b-verifier.log`, 2 mentions) : confiance haute maintenue.
- Le diff archivé et `rejeu-go-4-copie.py` sont régénérés après ces corrections (47 lignes de chaque côté, inchangé : les
  corrections portent sur l'en-tête, les étapes neuves et l'aiguillage, hors de la partie copiée).

## P1b et P3 (premier passage) : résultats (écrits à 2026-11-30T21:52:33Z)

Accord « J'approuve et j'autorise » (message à 21:51:27Z), à « Approuves-tu la politique sur le fond et autorises-tu le
téléchargement du .asc puis les pas de la VM ? » : politique approuvée sur le fond ; `asc_domaine`, `racine`, `go_domaine`,
`transporter`, `verifier`, `repetition`, `vsa_essai` et `rebuild` autorisés.
- **P1b** ([journal](e9-asc_domaine.log), 21:51:36Z) : HTTP 200 depuis `dl.google.com`, 833 octets, sha256 `0e606f10…` ;
  `gpgv` : `VALIDSIG` de la sous-clé `0E225917…`. **Tenue.**
- **P3, premier passage** ([journal](e9-racine-1.log), 21:51:38Z) : **bilan KO par un défaut du script, pas de la mesure.**
  ssh recolle ses arguments en une seule ligne de commande : la liste des deux empreintes, qui contient une espace, est devenue
  deux arguments, et tous les attendus suivants ont glissé d'un rang. Les valeurs mesurées sont celles prédites :
  - sha256 `9849f4e0…` ; **`sqv` code 0, empreinte primaire `EB4C1BFD…` de la clé de Google** (la mesure non faite jusqu'ici) ;
  - chroot sans Go `aec1c7a9…`, avec Go **`6e91a3c7…`** (696 913 920 octets), couche **`afb00709…`** : chacune affichée en
    regard de l'attendu du rang précédent.
  Seule `EB4C1BFD…` a été cherchée dans la sortie de `sqv` (premier mot de la liste coupée) : c'est celle que `sqv` imprime.
- **Correction** (avant le second passage) : empreintes passées séparées par des virgules, découpées dans la VM, dans `racine`
  et dans `go_domaine` ; commentaire daté dans le script. Journal raté renommé `e9-racine-1.log`. **Second passage : mêmes
  attendus que P3**, `trixie-amd64-go.tar` refait (effacé puis recopié par l'étape).

## P3 (second passage), P2, P4, P5 : résultats (écrits à 2026-11-30T21:53:44Z)

- **P3** ([journal](e9-racine.log), 21:52:39Z à 21:52:49Z) : sha256 `9849f4e0…` ; `sqv` code 0, empreinte `EB4C1BFD…` ; chroot
  sans Go `aec1c7a9…` ; avec Go **`6e91a3c7…`** ; couche **`afb00709…`**, égale à la couche 2 de `627a3614` ; tar 1.35,
  gzip 1.13 ; 11 337 Mo libres ; bilan tout OK. **Tenue.** La racine avec Go amont est refaite dans le domaine, hors de la
  plateforme, à l'identique.
- **P2** ([journal](e9-go_domaine.log), 21:52:51Z à 21:52:54Z) : sha256 `ccfe7ae8…` sur l'hôte et dans la VM ; signature par
  `gpgv` sur l'hôte (`0E225917…`) et par `sqv` dans la VM (`EB4C1BFD…`) ; `/opt/go1.26.10/go` en go1.26.10 (root:root, 755,
  15 045 fichiers, 270 Mo) ; `/usr/local/go` toujours go1.26.11. **Tenue.**
- **P4** ([journal](e9-transporter.log), 21:52:58Z à 21:53:02Z) : sujet et `.att` copiés ; **6 bundles** ; 7 entrées lues, aux
  digests prédits, dont le manifeste seul de `627a3614` ; bundle git de 8 Ko (comme le 16/11 et le 25/11) ; 354 Mo transportés
  (402 Mo le 16/11). **Tenue.**
- **P5** ([journal](e9-verifier.log), 21:53:10Z à 21:53:20Z) : **6 bundles vérifiés sur 6**, provenance `c8945ca4` extraite
  (jeton de la TSA à 16:14:10Z) ; section 1 et 8 entrées OK, digests recalculés égaux ; commit `6391fd43` présent, arbre
  propre ; **15 lignes clés sur 15** ; **`go1.26.10 ; toolchain du domaine : go1.26.10`** ; **couche du chroot `afb00709…`
  égale** ; `finishedOn` 2026-11-27T16:13:44Z ; **0 KO**. **Tenue.** Les 8 mentions « jeton » du journal sont les heures des
  jetons de la TSA (10 dans le journal du 16/11).

P6 (`repetition`) lancée en arrière-plan à la suite.

## P6 et P8 : résultats (écrits à 2026-11-30T21:55:42Z)

- **P6** ([journal](e9-repetition.log), 21:53:24Z à 21:55:16Z, lien établi, non comptée) : vendor en go1.26.10 (17 fichiers) ;
  sbuild code 0 en **105 s**, 0 ligne apt en http(s) ; deb `sample-app_1.0.0-4_amd64.deb` **`b87f58bd…`** (2 048 776 octets,
  celui de l'essai de R2) ; couche `a195a249…` ; **manifeste reconstruit `17cc214b…`** ; `PASSED`. **Tenue pour `PASSED`.**
  **Écart sur la durée** : 105 s, sous la fourchette prédite (300 à 1 500 s), tirée des 891 s du pod Kata de R2. La comparaison
  était mal fondée : je n'ai pas relevé ce que mesuraient ces 891 s dans le pod.
- **P8** ([journal](e9-vsa_essai.log), 21:55:24Z à 21:55:25Z) : vérification sans KO, `PASSED`, manifeste `17cc214b…` ; **2 KO**,
  exactement « lien coupé au départ » et « lien toujours coupé à la fin » ; bundle de `c8945ca4` unique parmi 6, revérifié ;
  délai tenu (21:55:16Z, au moins 24 h après 16:13:44Z le 27/11) ; `verifier.version.go` = **go1.26.10** ; `vsa_deb.py`
  `8ef988ea…` ; aucun énoncé écrit ; les trois fichiers de la clé présents, non lus. **Tenue.**
- **P7** : `ATTENTE_HORS_LIGNE=1200` (le minimum prédit ; plus de dix fois la durée de P6), lancé en arrière-plan à la suite.

## Après P11 : porte et relevé de Zot, prédictions (écrites à 2026-11-30T21:56:50Z, avant tout lancement)

- **P12, porte rejouée** : [`porte-go-9.sh`](../porte-go-9.sh), copie de `porte-go-4.sh` (23 lignes changées : en-tête, Jobs
  `07d-deb9` et `07d-deb9-06`, dossier, journaux `porte-go-9-*`, attendus de J2). Cluster, deux Jobs : **accord nommé**.
  Attendus : J0 liste du cluster = dépôt, aucun PipelineRun en cours ; **J1** deb `17cc214b` : ec en succès, sans violation,
  avertissement `trusted_task.tagged`, **horodatage 6/6 enveloppes**, les 5 règles du PoC ; **J2 : VSA `ok` (1/1), scan `ok`**
  (scan `dc00b45b` du 30/11 et ceux du CronJob, 7 jours admis) ; J3 deb `60f25f5c` : `true`, VSA et scan `ok` (son dernier scan,
  du 26/11 à 11:17Z, reste recevable jusqu'au 03/12 à 11:17Z : **à jouer avant**). Confiance haute pour J1 et J3, moyenne pour
  le nombre d'enveloppes (6 attendu, lu le 30/11 dans Zot).
- **P13, `releve-zot.sh`** : le cas « VSA du deb 17cc214b, avant le rejeu de la 10 » attend 0 ; après P10, il vaudra 1. Additif
  daté à écrire alors (le cas passe à 1, libellé « après le rejeu de la 10 »), puis passage `-5` : **21 cas, 0 écart** attendu.
- **Trace dans Grafana** : le push de P10 lu par l'auditeur dans Loki (requête sur `builds/vsa/sample-app-deb`), comme
  `r5-push-loki.log` du 25/11 : `HEAD` 404, `POST` 401 puis 202 au compte `poc-replay`, `PUT` du manifeste en 201.
- **Poussée avant P9** : la liste revue a changé depuis la dernière poussée (`2d46c159`) par quatre commits, `9d730488`,
  `aa972022`, `73e6a2e4` et `e0f94cf4` ; diff complet : [e9-liste-revue.diff](e9-liste-revue.diff) (44 lignes). À relire
  par le propriétaire avant la poussée.

## P7 : résultat (écrit à 2026-11-30T22:15:55Z)

[Journal](e9-rebuild.log), 21:55:30Z à 22:15:33Z, `ATTENTE_HORS_LIGNE=1200` : délai de 4 661 min depuis la fin du build ;
interface `vnet3` ; lien coupé à 21:55:31Z, rétabli à 22:15:31Z ; porteuse à 0 au départ et à la fin dans la VM ; **sortie de
la VM inchangée** pendant la coupure (`tx_bytes=1672569`, `tx_packets=15748`) ; vendor en go1.26.10 ; sbuild code 0 en 104 s,
0 ligne apt en http(s) ; deb **`b87f58bd…`** ; **manifeste reconstruit `17cc214b…`** ; `PASSED` ; fini à 21:57:40Z, avant
le rétablissement. Lien relu après coup : `vnet3 up`. **Tenue.**

**Rejeu fait jusqu'au rebuild, 0 écart de fond** : le domaine reconstruit hors ligne, avec une racine refaite par lui-même (Go
amont vérifié par sha256 et signature), le deb 1.0.0-4 identique à celui de la plateforme. Écarts consignés : `gpgv` absent
(V3), défaut d'arguments de `racine` (premier passage), durée de P6 mal prédite.

**Reste, dans l'ordre** : relecture par le propriétaire des quatre commits de la liste revue ; poussée de HEAD (« Pousse »,
commit nommé) ; P9 `vsa` avec `POLITIQUE_COMMIT=9d98a475` (dernier commit qui touche la politique, sha256 `b7d9e35f…`) ;
P10 `pousser_vsa` (accord nommé) ; P11 `lire_vsa` ; P12 porte (accord, avant le 03/12 à 11:17Z) ; P13 relevé de Zot.

## Poussée, P9 à P13 : résultats (écrits à 2026-11-30T22:19:27Z)

- **Poussée** : « Pousse 1d56ff9e » (message à 22:16:44Z), après relecture de la liste revue. `verif-push.sh` tenu (363 = 363
  fichiers) ; `2d46c159..1d56ff9e` poussé à 22:16:57Z ; `ls-remote` = `1d56ff9e`. Rien commité ensuite avant `vsa` (garde : HEAD
  sur une branche distante).
- Accord « J'autorise les trois » (message à 22:17:20Z), à « Autorises-tu la signature de la VSA, son push dans Zot, puis la
  porte rejouée ? ».
- **P9** ([journal](e9-vsa.log), 22:17:29Z à 22:17:31Z, `POLITIQUE_COMMIT=9d98a475`) : toutes les conditions OK (porteuse à 0
  au départ et à la fin, bundle de `c8945ca4` unique et revérifié, délai) ; **énoncé `PASSED`**, sujet `17cc214b`,
  `POC_REPLAY_BIT_IDENTIQUE`, `timeVerified` 21:57:40Z, politique à `9d98a475` (sha256 `b7d9e35f…`), `inputAttestations` =
  bundle `dc03a95d…`, `verifier.version.go` = go1.26.10 ; signé dans la VM sous `unshare -rn` par la clé du domaine, sans
  journal de transparence ni horodatage, revérifié. Énoncé `df6085ea…`, bundle `f2462c35…` ([énoncé](e9-vsa-enonce.json),
  [bundle](e9-vsa.bundle.json)). **Tenue.**
- **P10** ([journal](e9-pousser_vsa.log), 22:17:36Z à 22:17:40Z) : bundle revérifié sur l'hôte sans connexion hors de Zot ;
  **manifeste `5bca79d7…`** poussé par digest dans `builds/vsa/sample-app-deb` (compte `poc-replay`), seul referrer de
  `17cc214b` ; referrers (0) et étiquettes de `builds/sample-app-deb` inchangés. **Tenue.**
- **P11** ([journal](e9-lire_vsa.log), 22:17:45Z) : VSA acceptée par la clé du domaine, refusée par celle de Chains ; provenance
  refusée par la clé du domaine, acceptée par celle de Chains (6 énoncés) ; aucune connexion hors de Zot. **Tenue.**
- **P12** ([journal](porte-go-9-juger.log), 22:17:50Z) : J0 liste du cluster = dépôt, 0 PipelineRun en cours ; **deb `17cc214b`** :
  ec en succès, sans violation, `trusted_task.tagged`, **horodatage 6/6**, les 5 règles du PoC, **VSA `ok` (1/1 retenue)**,
  **scan `ok`** ; deb `60f25f5c` : `true`, 8/8, VSA et scan `ok`. **0 écart. Tenue.** Non prédit : la durée du conteneur `ec`
  (6ᵉ champ de `VERDICT`) vaut 3 s, contre 1 s le 27/11 ; ce n'est pas un critère.
- **P13** : `releve-zot.sh`, additif daté (le cas VSA de `17cc214b` passe à 1, « après le rejeu de la 10 ») ; passage `-5`
  ([journal](../../20-kpi/resultats/e1-releve-zot-5.log)) : **21 cas, 0 écart**, `17cc214b` avec 6 attestations, VEX 1, VSA 1,
  scan, provenance SLSA v1. Les 4 lignes jeton|token sont des masques, comme dans `-4`. **Tenue.**
- **Grafana** ([journal](e9-vsa-loki.log), lu à 22:18:27Z par l'auditeur, script [`vsa-loki.sh`](../vsa-loki.sh)) : `HEAD` 404,
  `POST` 401 puis 202 `poc-replay`, `PUT` du blob 201, `PUT` du manifeste 401 puis 201 `poc-replay`, puis les lectures de
  `pousser_vsa` et de `lire_vsa`. Conforme au 25/11.

**Étape 9 : faite.** Le deb 1.0.0-4 `17cc214b` a sa VSA (`PASSED`, bit identique), signée par le domaine après un rebuild hors
ligne sur une racine avec Go amont refaite par le domaine, poussée dans Zot, lue dans Grafana, et retenue par la porte. Écarts
du parcours : `gpgv` absent (V3), défaut d'arguments de `racine` (premier passage), durée de P6. `sc-replay` reste démarrée.

**Additif (note de 2026-11-30T22:21:28Z), après la VSA, sur avis du conseiller.**
- **Empreintes** : les sha256 de `verifier_deb.py` (`e5c224b7…`), `rebuild_deb.sh` (`c00c987a…`) et `vsa_deb.py` (`8ef988ea…`)
  inscrits dans `verifier.version` sont égaux à ceux des fichiers à `1d56ff9e`, le commit poussé (`git show`).
- **Écart de la politique figée (section 4 bis)** : ma retouche y range `rejeu-go-4.sh` parmi le code que « l'hôte copie dans
  la VM » et dont le sha256 est « inscrit dans la VSA ». Or `rejeu-go-4.sh` tourne sur l'hôte (seuls ses blocs `racine` et
  `go_domaine` passent dans la VM), et `verifier.version` ne porte que les trois scripts du domaine. **Le texte signé promet
  plus que la VSA ne contient.** Le script est versionné et poussé (`1d56ff9e`), et sa sortie de `racine` est revérifiée par
  `verifier_deb.py` (couche du chroot), mais son empreinte n'est pas dans la VSA. Corriger demande une politique neuve et une
  VSA neuve : choix du propriétaire.

## Décision (note de 2026-11-30T22:38:53Z) : écart de la section 4 bis gardé

« Pousse, garde l'écart » (verbatim, message à 22:38:18Z), à « Pousses-tu bd455a77, et que fait-on de l'écart de la section 4
bis ? ». **L'écart est gardé comme réserve de clôture** : la politique figée à `9d98a475` et la VSA `5bca79d7` restent telles
quelles ; `rejeu-go-4.sh` est versionné et poussé, mais son empreinte n'est pas dans la VSA.

**Poussée** : `verif-push.sh` tenu (0 fichier : rien de neuf à pousser). La branche distante portait déjà `bd455a77` :
`git push` répond « Everything up-to-date ». Le journal des références montre `bd455a77` arrivé par un rapatriement
(`fetch`) à 22:25:47Z, et non par une poussée de cette copie ; je ne l'ai pas poussé moi-même. `ls-remote` = `bd455a77`, relu
à 22:38:29Z.
