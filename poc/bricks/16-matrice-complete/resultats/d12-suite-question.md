# Debian 12 après S : question de la suite, préparée à sec le 10/12/2026

Préparée sur « continue » (10/12), après S. Rien n'a été lancé pour l'écrire : ni `kubectl`, ni ssh, ni VM, ni Zot, ni Grafana. Tout ce qui suit est **lu**, rien n'est mesuré.

## Où en est la cible

- Le deb bookworm `ca044da7` a sa provenance de Chains, son horodatage, son scan signé et ses signes : dépôt apt signé par la clé du PoC et attestations de lien ([`d12-s-predictions.md`](d12-s-predictions.md), bilan).
- Deux builds ont donné le même manifeste `ca044da7` : le banc de D et le PipelineRun `d-16-d12-deb-1`. Les deux tournaient dans le même domaine, le cluster.
- La porte ne le refuse plus que par la VSA absente (S-12) : 0 VSA sous `builds/vsa/sample-app-deb12`.

## Ce que dit le précédent

- **Exigence B8** ([docs/01](../../../../docs/01-exigences.md), ligne 17) : « bit-identique » sur debian-12, ubuntu-24.04, alma-9 et centos-stream-10, signés en OpenPGP avec attestation de lien.
- **Debian 13 (06)** ([docs/03](../../../../docs/03-validation-briques.md), ligne 30) : le deb a été « reconstruit hors ligne dans `sc-replay` », avec une VSA. Le jalon S6b de la 06 est en tête de [`s6b.sh`](../../06-deb-sbuild/s6b.sh) : chroot reconstruit dans le domaine de la 10.
- **Deb 1.0.0-4 (07d)** : même chemin à l'étape 9, par [`rejeu-go-4.sh`](../../07d-deb-go126/rejeu-go-4.sh). Il réutilise le chroot trixie de la 06, déjà présent dans la VM, et y ajoute Go amont.
- **Porte** ([`vsa.sh`](../../08-trust-plane/politique/porte/vsa.sh)) : elle dérive `builds/vsa/sample-app-deb12` du nom de l'image. Elle exige :
  - la clé publique du domaine de replay ;
  - le `verifier.id` fixé ;
  - `verificationResult` à `PASSED`.
- **Zot** ([`zot.json`](../../08-trust-plane/stockage/zot.json), lignes 119 à 139, fichier du dépôt) : `poc-replay` crée par digest, sans étiquette. La configuration en service n'a pas été relue.

Pour Debian 13, « bit-identique » s'est donc lu comme une reconstruction dans le domaine indépendant, avec sa VSA. Debian 12 n'a pas encore cette reconstruction.

## Question 1 : la suite de la cible Debian 12

La réponse ne vaut que la préparation à sec. Rien ne démarre, ni la VM, ni le réseau, ni aucune signature.

| Option | Contenu | Prix lu |
|---|---|---|
| **Rejeu et VSA, à sec** | Dessiner et prédire à sec le rejeu de `ca044da7` dans `sc-replay`, sur le modèle de S6b (06) et de l'étape 9 (07d). Une VSA serait poussée sous `builds/vsa/sample-app-deb12`. | Le chroot bookworm n'existe pas dans la VM. Il faudra le reconstruire dans le domaine : le modèle de S6b est mmdebstrap par apt, ce qui demande un réseau de la VM. Ce point n'est pas encore dessiné. Il faudra ensuite des accords à part : démarrer `sc-replay` (arrêtée le 30/11, état actuel non relu), sa sortie réseau, sudo dans la VM, la signature de la VSA, sa poussée et une poussée git (la VSA refuse tant que HEAD n'est pas poussé, en-tête de `rejeu-go-4.sh`). |
| **Clore la cible, réserves** | Consigner Debian 12 comme faite, avec deux réserves : pas de reconstruction indépendante ni de VSA, donc la porte refuse le deb (écart au précédent de Debian 13) ; scan planifié non observé. Puis choisir la cible suivante. | Aucune action. L'écart au précédent reste écrit dans docs/03 et le README. |

## Hors de la question

- **Réserve « scan planifié »** : le CronJob `scan-sample-app-deb12` aurait dû tourner les 09/12 et 10/12 à 13:15 UTC. Ces passages ne sont pas relus. Les relire demande `kubectl` et Grafana, donc un accord nommé, quelle que soit la réponse.
- **Cible suivante** (Ubuntu 24.04, AlmaLinux 9, CentOS Stream 10) : elle fera l'objet d'un second envoi, car sa recommandation dépend de la réponse à la question 1.
- **Poussée** : rien n'est poussé depuis `423d6731`. Elle reste une question à part, jamais dans le même envoi qu'une clôture.
- **Secret « lien »** : il expire au plus tard le 2026-12-11T13:24:43Z. Aucune des deux options ne s'en sert.

## Relectures

Le conseiller relit ce fichier après son commit. Les retouches éventuelles sont notées ici.
