# Debian 12 après S : question de la suite, préparée à sec le 10/12/2026

Préparée sur « continue » (10/12), après S. Rien n'a été lancé pour l'écrire : ni `kubectl`, ni ssh, ni VM, ni Zot, ni Grafana. Tout ce qui suit est **lu**, rien n'est mesuré.

## Où en est la cible

- Le deb bookworm `ca044da7` a sa provenance de Chains, son horodatage, son scan signé et ses signes : dépôt apt signé par la clé du PoC et attestations de lien ([`d12-s-predictions.md`](d12-s-predictions.md), bilan).
- Deux builds ont donné le même manifeste `ca044da7` : le banc de D et le PipelineRun `d-16-d12-deb-1`. Les deux tournaient dans le même domaine, le cluster.
- La porte ne le refuse plus que par la VSA absente (S-12) : 0 VSA sous `builds/vsa/sample-app-deb12`.

## Ce que dit le précédent

- **Exigence B8** ([docs/01](../../../../docs/01-exigences.md), ligne 17) : « bit-identique » sur debian-12, ubuntu-24.04, alma-9 et centos-stream-10, signés en OpenPGP avec attestation de lien.
- **Debian 13 (06)** ([docs/03](../../../../docs/03-validation-briques.md), ligne 30) : le deb a été « reconstruit hors ligne dans `sc-replay` », avec une VSA. Ce rejeu est le jalon S6b, en tête de [`s6b.sh`](../../06-deb-sbuild/s6b.sh) : c'est le **contrôle 6 du deb**, pris sur décision du propriétaire du 12/11/2026 (point 3), chroot reconstruit dans le domaine de la 10. Aucun texte lu ne le rattache à B8.
- **Deb 1.0.0-4 (07d)** : même chemin à l'étape 9, par [`rejeu-go-4.sh`](../../07d-deb-go126/rejeu-go-4.sh). Il réutilise le chroot trixie de la 06, déjà présent dans la VM, et y ajoute Go amont.
- **Porte** ([`vsa.sh`](../../08-trust-plane/politique/porte/vsa.sh)) : elle dérive `builds/vsa/sample-app-deb12` du nom de l'image. Elle exige :
  - la clé publique du domaine de replay ;
  - le `verifier.id` fixé ;
  - `verificationResult` à `PASSED`.
- **Zot** ([`zot.json`](../../08-trust-plane/stockage/zot.json), fichier du dépôt) : `poc-replay` crée par digest, sans étiquette, sous le motif `builds/**` (lignes 119 à 139). Les motifs plus longs (`builds/fermetures/**`, `builds/scan/**`, `builds/vex/**`) ne captent pas `builds/vsa/sample-app-deb12` (relevé des clés par python, 10/12). La configuration en service n'a pas été relue.
- **Brique 16** ([README](../README.md)) :
  - le point 5 (ligne 55) est ouvert : « bit-identique », c'est deux builds par cible, comme pour les 05 et 06, ou davantage (rejeu indépendant de la 10) ;
  - la ligne 61 dit : « La porte reste hors de cette brique ».

Aucune ligne lue ne fait de l'admission par la porte une condition de la cible. La question tranche donc un point ouvert ; elle est posée **sans recommandation**, comme celle du 07/12 à 10:38:35Z.

## Question 1 : le point 5 (« bit-identique ») pour les cibles de la 16

La réponse ne vaut que la préparation à sec : rien ne démarre, ni la VM, ni son réseau, ni aucune signature. Elle tranche le point 5 pour les **quatre cibles**, comme B2 l'a fait pour les dépôts. Le propriétaire peut la borner à Debian 12 par une réponse libre.

| Option (libellé) | Contenu | Prix lu |
|---|---|---|
| **« VSA à sec maintenant »** | Rejeu indépendant et VSA pour chaque cible, en commençant tout de suite par Debian 12 : rejeu de `ca044da7` dans `sc-replay`, dessiné et prédit à sec sur le modèle de S6b (06) et de l'étape 9 (07d). La VSA serait poussée sous `builds/vsa/sample-app-deb12`. | Le chroot bookworm n'existe pas dans la VM ; il faudra le reconstruire dans le domaine. Le modèle de S6b est mmdebstrap par apt, ce qui demande un réseau de la VM ; ce point n'est pas encore dessiné. Il faudra ensuite des accords à part : démarrer `sc-replay`, sa sortie réseau, sudo dans la VM, la signature de la VSA, sa poussée, et une poussée git (la VSA refuse tant que HEAD n'est pas poussé : en-tête de `rejeu-go-4.sh`). Arrêt de `sc-replay` et contenu de la VM : lus dans une mémoire du 30/11, antérieure au rejeu de zéro du 01/12, non relus. |
| **« VSA en fin de matrice »** | Rejeu indépendant et VSA pour chaque cible, mais reportés et groupés après les builds des quatre cibles. Debian 12 est consignée dès maintenant avec une **VSA reportée** ; on passe au choix de la cible suivante. | Rien maintenant. La porte refuse le deb bookworm jusqu'au rejeu groupé. Les accords de la VM viendront une seule fois, en fin de matrice. |
| **« Deux builds suffisent »** | Le point 5 est tranché à deux builds par cible, comme le texte des 05 et 06. Debian 12 est faite. Réserve **définitive** : pas de rejeu indépendant ni de VSA, la porte refuse le deb (écart au contrôle 6 que la 06 avait joué). On passe au choix de la cible suivante. | Aucune action, ni maintenant ni plus tard. L'écart reste écrit dans docs/03 et le README. |

## Hors de la question

- **Réserve « scan planifié »** : le CronJob `scan-sample-app-deb12` aurait dû tourner les 09/12 et 10/12 à 13:15 UTC. Ces passages ne sont pas relus. Les relire demande `kubectl` et Grafana, donc un accord nommé, quelle que soit la réponse.
- **Cible suivante** (Ubuntu 24.04, AlmaLinux 9, CentOS Stream 10) : elle fera l'objet d'un second envoi, car sa recommandation dépend de la réponse à la question 1.
- **Poussée** : rien n'est poussé depuis `423d6731`. Elle reste une question à part, jamais dans le même envoi qu'une clôture.
- **Secret « lien »** : il expire au plus tard le 2026-12-11T13:24:43Z. Aucune des deux options ne s'en sert.

## Réponse du propriétaire

Question posée le 10/12 à 15:48:39Z, réponse à 15:55:37Z (journal de la session) : « VSA à sec maintenant », sans recommandation de la session.

Le point 5 est tranché pour les quatre cibles : chaque cible aura un rejeu indépendant dans `sc-replay` et une VSA. On commence par Debian 12 (`ca044da7`). Pour l'instant, seuls le dessin et les prédictions se font, à sec. Démarrer la VM, ouvrir son réseau, sudo, signer et pousser la VSA, et pousser git demanderont chacun un accord à part.

## Relectures

Le conseiller a relu ce fichier après `9ef858d6`. Retouches faites ensuite, **non relues** :
- le rejeu de la 06 est présenté comme le contrôle 6, sans le rattacher à B8 ;
- le point 5 et la ligne 61 du README sont cités ; la question est posée sans recommandation ;
- la portée de la réponse est écrite (les quatre cibles) ;
- l'option de clôture est scindée entre VSA reportée et réserve définitive ;
- les motifs de `zot.json` ont été relevés ;
- l'état de `sc-replay` est marqué « non relu ».
