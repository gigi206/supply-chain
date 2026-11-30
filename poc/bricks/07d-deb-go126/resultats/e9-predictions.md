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
