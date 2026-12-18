# Brique 16, Ubuntu 24.04, jalon T : comment les paquets noble entrent-ils dans le cluster ?

Préparée à sec le 14/12/2026, après la sonde H ([prédictions de T](u24-t-predictions.md), [journal](u24-t-sonde.log)). **Aucune requête de plus** : l'accord de la sonde couvrait deux GET en HTTP, sans reprise.

## Ce que la sonde a établi

`http://snapshot.ubuntu.com/…/dists/noble/InRelease` répond **301 vers `https://`** : `snapshot.ubuntu.com` ne sert pas en HTTP.

**Toute voie qui télécharge dans le cluster exige donc le port 443.** La politique `prefetch-deb-sortie` en service n'ouvre que le 80 (lue le 07/12). Changer d'image seule ne règle rien.

## Lectures faites pour cette question (locales)

- **La porte exige un `prefetch-deb` dans le cluster pour P.** `porte.rego` (08, règle `fermeture_plateforme`, lignes 160 à 187) n'admet la fermeture deb (`FERMETURE_DEB_ARTIFACT_INPUTS` de `preparer-deb`) que si sa provenance est celle d'une PipelineRun à **deux tâches exactement, `prefetch-deb` et `publier-fermeture`**, sous `builds/fermetures/`. La pipeline de P de bookworm a bien cette forme (`prefetch-deb-sample-app.yaml`, lignes 196 et 215). La porte reste hors de cette brique.
  - **Conséquence** : P téléchargera la fermeture noble dans un pod `prefetch-deb`. **Un changement de politique est inévitable pour P**, quelle que soit la voie de T.
  - **Écarté en une ligne** : un `prefetch-deb` qui lirait Zot (archive déposée par l'hôte). La politique de ses pods n'ouvre aucune adresse privée, donc c'est aussi un changement de politique, avec en plus un additif à l'ADR 0002.
  - Le premier jet de cette note (`8c21cc63`) recommandait « Hôte puis Zot » sans cette lecture. Il est corrigé ici.
- **Sélecteur de la politique** : `tekton.dev/task: prefetch-deb`. Les noms des tâches sont gardés, donc **ouvrir 443 vaudrait aussi pour les pods trixie (06, 07d) et bookworm**. Un sélecteur plus étroit, par une étiquette posée sur la PipelineRun, n'est pas lu : à voir aux prédictions de la politique.
- **apt sans magasin de certificats** : le binaire `usr/lib/apt/methods/http` de l'image, lu sans exécution, contient les chaînes `Verify-Peer`, `CaInfo` et « No system certificates available. Try installing ca-certificates. ». Ce n'est **qu'un indice** : on ne sait pas, à la lecture, si `Verify-Peer=false` suffit sans aucun certificat. Seule une sonde le dirait.
- **`ca-certificates`** n'est dans aucune des trois listes. Il dépend d'`openssl`, absent aussi. Sa version de `noble-security` est `20261130ubuntu0.24.04.1` (131 432 octets, sha256 `6feae112…`, index du cache). Le pod `prefetch-deb` est non root et sans capacité : il ne peut rien installer. Il faudrait des certificats montés (objet neuf) ou une image dérivée.
- **Où la signature des `InRelease` est vérifiée** : sur l'hôte, au relevé et en E1 de BE1 (signataire `F6ECB376…`, clé de J2). Les tâches n'épinglent que des sha256, comme pour bookworm.
- **Précédents de 443** : `prefetch-rpm` (05) et `prefetch-gomod` (03) sortent en 443 vers les adresses publiques, par décision du propriétaire. Pour le rpm, l'en-tête de la politique dit « TLS en plus » de l'intégrité par signatures.
- **Posture du deb en service** : HTTP seul, intégrité par les sommes. L'en-tête de `prefetch-deb-sortie.yaml` (lignes 7 et 8) dit « http seul, l'amorce n'ayant pas de certificats ».
- **Précédent du mécanisme de montage** : `preparer-builder` monte déjà un ConfigMap de certificats, `ca-poc`, en lecture seule (lignes 34 à 49 de la source).
- **Précédents d'entrées venues de l'hôte** (sûrs) : Go (07d), Node (N4) et l'image (I), vérifiés sur l'hôte, publiés par digest dans Zot, puis tirés par une tâche et inscrits dans la provenance. L'ADR 0002 garde le deb sur l'instantané (point 5) : une entrée de paquets Ubuntu par l'hôte demanderait un additif qui change ce point.
- **Caches** : sur les 205 chemins de l'union, 147 `.deb` sont déjà dans les caches de BE1 et de L1, vérifiés par sha256 le 14/12. Les **58 autres** (racine seule) font 9 166 932 octets. Les deux `InRelease` et les quatre `Packages.xz` sont dans le miroir de BE1, vérifiés en E1.

**Écarté en une ligne** : `archive.ubuntu.com` sert en HTTP, mais ce n'est pas un instantané. RV ne pourrait pas tenir.

## Voies

Toutes gardent le prefetch unique et la variante de `preparer-builder` acceptés à 16:18:58Z, sauf la troisième.

| Voie (libellé) | T | P | Prix |
|---|---|---|---|
| **« 443 avec certificats »** | La copie de `prefetch-deb` passe `-o Acquire::https::CaInfo=<lot monté>` à `apt-helper`. Le lot est un ConfigMap neuf de `builds`, monté comme `ca-poc`, et bâti sur l'hôte depuis `ca-certificates` de `noble-security`, `.deb` vérifié par la chaîne de l'`InRelease`. Ce `.deb` livre probablement les certificats un par un et laisse le script d'installation fabriquer le lot : c'est **à lire dans le `.deb`**. S'il est fabriqué, le lot est un objet de session, bâti sans rien exécuter, avec un sha256 épinglé dans la tâche | Même tâche, même ConfigMap | **Accords, dans l'ordre** : téléchargement du `.deb` (131 432 octets) ; sonde de l'`apt-helper` de l'image en HTTPS avec ce lot, depuis l'hôte ; ConfigMap et politique (443 en plus du 80, pour tous les pods `prefetch-deb`) ; banc. Un objet neuf, à porter par les scripts de pose et de rejeu de zéro ; un lot à tenir à jour. **Ajoute l'authentification du serveur** à l'intégrité par les sommes, comme pour le rpm |
| « 443 sans vérif TLS » | La copie passe `-o Acquire::https::Verify-Peer=false` (et `Verify-Host`). L'intégrité vient toujours des sommes épinglées. C'est le plus petit diff | Même tâche, rien de plus | **Accords, dans l'ordre** : sonde de l'`apt-helper` de l'image en HTTPS sans certificat, depuis l'hôte, sur les deux fichiers de H ; politique (443 en plus du 80, pour tous les pods `prefetch-deb`) ; banc. **Garde la posture du deb en service** (HTTP, sommes seules) et y ajoute le chiffrement, sans authentifier le serveur. Une option `Verify-Peer=false` dans une tâche signée reste à justifier dans un audit |
| « Hôte pour T seul » | Un script de l'hôte assemble l'arbre avec les 147 `.deb` des caches, télécharge en HTTPS les 58 autres (9 166 932 octets), et le publie dans Zot comme un seul artefact (`entrees/builders/miroir-noble@sha256:…`). `preparer-builder` le tire avec Go et Node. T n'a plus de copie de `prefetch-deb`. Le `tar` de `outils-horodatage` n'est pas lu : le lieu d'extraction se fixera aux prédictions | P reste sur `prefetch-deb` en 443 : l'une des deux voies ci-dessus, en plus | Le changement de politique n'est pas évité, il est seulement reporté à P. Écriture dans Zot (environ 140 Mo), additif à l'ADR 0002 (point 5) pour T. La provenance de T cite un digest Zot. Défait le prefetch unique accepté à 16:18:58Z. Deux mécanismes au lieu d'un |
| « Pas maintenant » | T reste à l'état de prédictions | — | La cible Ubuntu attend, et le seuil des 2× approche |

## Recommandation

**« 443 avec certificats »**. Raisons, dans l'ordre :
1. P demande un changement de politique de toute façon : la porte exige un `prefetch-deb` dans le cluster. Un seul mécanisme pour T et P vaut mieux que deux.
2. TLS vérifié, comme pour le rpm (« TLS en plus » de l'intégrité par les sommes).
3. Pas de `Verify-Peer=false` dans une tâche signée.
4. La provenance de T et de P garde l'URL de l'instantané, comme pour Debian, sans additif qui change le point 5 de l'ADR 0002.

**Ce qu'elle coûte** :
- un objet de plus (ConfigMap et lot de certificats à tenir à jour), à porter par les scripts de pose et de rejeu ;
- une sortie de plus avant la première mesure : le `.deb` de `ca-certificates` ;
- la même sonde de l'`apt-helper` que l'autre voie 443 : `CaInfo` sans magasin système n'est lu que dans les chaînes du binaire ;
- 443 ouvert aussi pour les pods trixie et bookworm, sauf sélecteur plus étroit (non lu).

« 443 sans vérif TLS » est plus courte d'un objet et d'une sortie. Elle garde la posture actuelle du deb, sans authentifier le serveur.

## Ce que lance la réponse

La réponse ne vaut que la **préparation à sec** de la voie choisie :
- prédictions retouchées en additif ;
- dessin de la politique et du lot de certificats, s'il y a lieu ;
- script écrit, commité et relu ;
- une question nommée pour chaque sortie : requêtes, objet ou politique du cluster, écriture dans Zot.

Rien n'est téléchargé, rien n'est écrit dans Zot ni dans le cluster, aucune politique n'est changée sur cette seule réponse. **T-0** (forme de l'arbre, hors ligne) reste valable quelle que soit la voie ; il se joue après la réponse.

## Réponse

**« 443 avec certificats (Reco.) »** : question à 2026-12-18T10:10:22Z, réponse à 2026-12-18T10:35:14Z (journal de la session), après la décision des 2× (« Finir Ubuntu »). Elle ne vaut que la préparation à sec. Accords à venir, dans l'ordre : téléchargement du `.deb` de `ca-certificates`, sonde de l'`apt-helper` avec le lot, ConfigMap et politique (443), banc.

## Budget

À 16:22:11Z (heure de la sonde), la borne calendaire de la 16 vaut 234,4 h pour 160 h estimées. Le seuil des 2× (320 h) tombe vers le **2026-12-18 à 06:00Z**. Ce redessin l'entame. Restent T, B, L2, P, D, Q, S et RV : **la décision des 2× arrivera avant la fin de la cible Ubuntu.**

**Additif du 18/12** (09:41:09Z, `date -u`) : le seuil des 2× est **franchi** depuis le 2026-12-18 à 06:00:45Z ; borne calendaire de 323,7 h, dont 89,1 h sans commit après le 14/12 à 16:32:39Z. La [décision des 2×](deux-fois-question.md) passe avant toute suite de T. (Additif rattaché à la section Budget.)

## Relectures

- Cadrage relu par le conseiller avant l'écriture (après `b2ff1f3f`).
- Premier jet relu après `8c21cc63` : la recommandation reposait sur une ligne non lue, celle de P. Lecture de `porte.rego` faite, recommandation changée.
- Version recadrée relue après `5a12ca6c` : deux raisons de la recommandation reformulées (sonde commune aux deux voies 443, posture HTTP du deb en service), prix complétés. Ces retouches ne sont **pas relues**.
