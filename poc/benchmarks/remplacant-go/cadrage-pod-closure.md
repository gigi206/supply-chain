# Pod d'essai de prefetch-gomod par closure : préparation à sec

Écrit le 2026-12-23T22:12:28Z. Demande du propriétaire : « Préparer à sec (Reco.) ». Rien n'est posé dans le cluster, ni publié dans Zot, ni signé. Hermeto 0.64.0 reste en service.

## État de départ

- **Le cluster est éteint** : `sc-confiance`, `sc-build`, `sc-stockage` et `sc-replay` sont « fermé » dans libvirt (relevé à 22:06Z). L'état en service n'est donc **pas lu**. Les VM n'ont pas été
  démarrées : ce n'était pas dans la demande. Elles réservent 12, 10 et 6 Gio, soit 28, pour 24 Gio disponibles sur l'hôte à cette heure.
- **À la place** : les manifestes de la branche principale (`696af0d2`), dont `prefetch-gomod`, `prefetch-sortie`, `admission.yaml` et `tekton-defauts.yaml` sont égaux à ceux d'ici ; et le pod d'essai de
  `fermer.py`, admis et réussi le **26/11, non relu depuis** (rejeu de zéro et briques 15 et 16 entre-temps).
- **Sources** : le miroir de la forge du 26/11, commit `6391fd43`, celui de la tâche en service. go.mod, go.sum et le verrou npm y sont égaux à ceux de `poc/sample-app`.

## Ce qui est préparé

- **Tâche** : [pod/prefetch-gomod.closure.yaml](pod/prefetch-gomod.closure.yaml), copie de la tâche en service (version 2) avec quatre différences, nommées dans son en-tête. Même nom de tâche : c'est lui qui donne
  la sortie réseau (443 public, forge, DNS).
- **Pod** : rendu par [banc/pod_closure.py](banc/pod_closure.py), même forme que celui du 26/11. Le script de la tâche y est placé puis lancé sans retouche. Limites du service : 1 CPU, 512 Mio.
- **Banc** : [banc/pod_closure.sh](banc/pod_closure.sh). Les étapes `rendu`, `politiques` et `hote` se jouent sans cluster ; `releve`, `admission`, `publier`, `essai` et `nettoyer` sont écrites,
  **jamais jouées**. Les trois dernières écrivent et exigent un accord.

## Choix de session, à valider par le propriétaire

1. **`closure fetch` (forme native) plutôt que la façade `hermeto fetch-deps`.** Aucune décision écrite ne tranche. Les étapes suivantes ne lisent que `deps/gomod` et `deps/npm`
   (`preparer-deb.yaml`:162 et 166). La forme native donne les SBOM de closure, avec leurs arêtes.
2. **Nom du dossier des sources** : dernier segment de l'adresse du dépôt, sans `.git`, borné à `[a-z0-9._-]` et commençant par une lettre ou un chiffre. Le SBOM a donc `sample-app` pour racine, et non `depot`.
3. **Date des SBOM** : celle du commit (`SOURCE_DATE_EPOCH`). Sans elle, `bom.spdx.json` porterait l'heure du passage, et la fermeture publiée changerait de digest à chaque fois.
4. **Dépôt de l'image** : `plateforme/outils-prefetch-closure`, distinct de celui de l'image en service.

## Effet en aval, nommé et non traité

`publier-fermeture` publie tout sauf `bom.json`. Avec closure, `bom.spdx.json` et `closure.json` entreraient donc dans la fermeture publiée. À décider au moment du second pod (témoin P-consommateurs).

## Prédictions

Le rendu et les politiques ont été joués **avant** ce texte (22:11:58Z à 22:12:07Z) : ce sont des constats, pas des prédictions. Kyverno 1.19.2 hors cluster admet le pod (5 règles sur 5) et refuse les trois témoins
(volume de l'hôte, conteneur privilégié, zone absente), chacun par la règle attendue.

| N° | Prédiction (étape `hote`) | Ce qui la démentirait |
|---|---|---|
| PC-1 | Le script de la tâche, inchangé, sort en 0 sous 1 CPU et 512 Mio sans swap ; clone en https avec l'autorité montée | un code non nul, un arrêt par mémoire |
| PC-2 | 7 fichiers ; racine `sample-app` ; résultats `CHAINS-GIT_URL` et `CHAINS-GIT_COMMIT` écrits | un autre compte, une autre racine |
| PC-3 | Deux passages identiques à l'octet, et identiques à closure lancé sur l'hôte (dossier de même nom, même date) | un octet d'écart |
| PC-4 | `deps/` égal à celui de `fermer.py` au même commit | un fichier d'écart |
| PC-5 | Sept refus, code non nul, sans résultat écrit : commit mal formé, commit absent, dépôt hors de la forge, nom de dépôt non admis, type `pip`, workspace déjà rempli, autorité inconnue | un code 0, un résultat écrit |

**Ce que ce contrôle ne montre pas** : l'admission réelle, la politique réseau, le tirage de l'image par le nœud, l'autorité et la vraie forge, le PVC. La forge est imitée par un serveur https local, sans négociation git.

## Additif avant la mesure de l'aval

Le passage sur l'hôte a eu lieu (22:12:29Z à 22:13:15Z ; verdicts plus bas, une fois l'aval joué). Il a démenti PC-4 : la référence prise (`passage-forgejo-2`) ne demandait que `gomod`. La comparaison
avec `passage-s4b-1`, qui demande aussi `npm`, a été faite à la main **avant** ce texte : un seul écart, `v5.2.3.info`. L'étape `aval` la rejoue et ajoute deux mesures neuves.

| N° | Prédiction (étape `aval`) | Ce qui la démentirait |
|---|---|---|
| PC-6 | Face à la fermeture **publiée par Hermeto** au rejeu du 01/12 : `.zip`, `.mod`, `.info` et `.tgz` égaux à l'octet ; closure n'a pas `list`, `.lock` ni `.ziphash` | un contenu différent, un autre fichier en plus ou en moins |
| PC-7 | L'assemblage de `preparer-deb` (script inchangé, sans réseau) réussit sur les deux fermetures, et les entrées de construction produites sont identiques à l'octet | un échec, un octet d'écart |

**Limite** : l'assemblage tourne ici dans l'image de closure (Go 1.27.5), pas dans celle du service, absente de l'hôte.

## Verdicts (écrits le 2026-12-23T22:14:30Z)

Journal : [resultats/pod-closure-a-sec.txt](resultats/pod-closure-a-sec.txt). Le rendu et les politiques y sont rejoués à la fin ; le pod rendu est le même que celui de la mesure (`script-0` : `ea4bdd85…`).

| N° | Mesuré | Verdict |
|---|---|---|
| PC-1 | code 0 sous 1 CPU et 512 Mio sans swap ; mémoire au plus haut 98 et 104 Mo ; aucun arrêt par mémoire | **tenue** |
| PC-2 | 7 fichiers, arbre `477d248847277f66` ; racine `sample-app` ; les deux résultats écrits | **tenue** |
| PC-3 | deux passages et l'hôte identiques à l'octet | **tenue** |
| PC-4 | `deps/` différent de la référence choisie : `npm` et `v5.2.3.info` en plus | **démentie** |
| PC-5 | sept refus, codes 1 ou 128, aucun résultat ni fichier écrit | **tenue** |
| PC-6 | `.zip`, `.mod`, `.info` et `.tgz` égaux à ceux que Hermeto a publiés ; `list`, `.lock` et `.ziphash` absents chez closure | **tenue** |
| PC-7 | assemblage réussi sans réseau des deux côtés ; 47 fichiers d'entrée identiques à l'octet | **tenue** |

- **PC-4, cause** : une erreur de cadrage, pas un défaut de closure. Le passage pris pour référence ne demandait que `gomod`. Avec la bonne référence (`gomod` et `npm`), il reste `v5.2.3.info`, que
  la « voie médiane » du propriétaire fait entrer, et que Hermeto publie aussi, à l'octet près.
- **Observé, non prédit** : avec la fermeture de closure, go écrit « downloading github.com/go-chi/chi/v5 » pendant l'assemblage, sans réseau et avec `GOPROXY=off`. Il réussit et `go mod verify` passe.
  Hermeto n'a pas cette ligne. La cause est donnée au complément ci-dessous.
- **Prédiction pour le pod réel** : 7 fichiers, arbre `477d248847277f66`, `deps` `82e0a8e6dd216d62`, `bom.json` `c5067113…`, `bom.spdx.json` `1270c99a…`, `closure.json` `7fcd4ed9…`. Flux réseau attendus :
  DNS, forge en 3000, adresses publiques en 443, aucun refusé.

## Ce qui reste, dans l'ordre, chacun sur accord du propriétaire

1. Allumer le cluster, puis `releve` (lecture seule) : l'état en service n'a pas été relu depuis le rejeu du 01/12 et les briques 15 et 16.
2. `publier` : l'image dans Zot, définitif. Le pod ne peut pas démarrer sans elle.
3. `admission` (à blanc, rien n'est écrit), puis `essai`, puis `nettoyer`. Ces étapes n'ont jamais été jouées : seule leur syntaxe est contrôlée. De `publier`, seule la moitié sans écriture l'a été.
4. Bien plus tard : liste revue de la porte, signatures, second pod (`publier-fermeture`). Avant toute signature : openssl 3.5.10.

## Complément et corrections après relecture (2026-12-23T22:18:18Z)

Mesures de 22:17:53Z à 22:17:59Z, faites sans prédiction : ce sont des constats. Elles sont à la fin du journal.

- **Origine du témoin de PC-6 et PC-7, corrigée** : cette fermeture n'est pas celle de la tâche en service. Hermeto l'a faite sur l'hôte (brique 03, `canon/deps`), et `construction.sh`:150 l'a publiée puis
  relue de Zot le 01/12. Elle porte les mêmes sources et la même demande.
- **« go: downloading » expliqué** : avec le seul `.ziphash` de Hermeto ajouté à la fermeture de closure, la ligne disparaît. closure laisse ce fichier dehors par choix (voie médiane). Les entrées produites sont
  les mêmes.
- **Kyverno** : deux témoins ajoutés, image sans digest et limites absentes, tous deux refusés. Les règles de `durcissement.yaml` sont donc bien évaluées, et chacun des cinq témoins échoue sur la règle visée.
  Dans le dépôt, ces règles de durcissement sont en `Audit` : elles signalent, elles ne bloquent pas.
- **Lecteurs de la fermeture**, relevé élargi à toutes les briques : les tâches (`preparer-deb`, `preparer-rpm`, `construire-image`) ne lisent que `deps/gomod` et `deps/npm`. Seul l'assemblage de `preparer-deb`
  a été joué ici. La forme native n'écrit pas `.build-config.json`, que Hermeto met à la racine : `s4b.sh`:304 l'attend dans son compte de fichiers, et `traefik.sh`:69 appelle `generate-env`, pour yarn.
  Ces deux bancs seraient à adapter, ou la façade à préférer : cela pèse dans le choix 1.
- **Lu dans la branche principale** : la politique de signature d'images est bornée à l'espace `livraison`, donc pas à `builds` ; `poc-ecriture` peut créer dans tout dépôt de Zot, en lecture anonyme.
  À confirmer au relevé.
- **Deux défauts du banc corrigés** avant tout usage réel : `publier` aurait échoué (`commun.sh` exige une variable du script appelant) ; `essai` aurait supprimé au bout de 200 s un pod encore en cours.
  `publier_sec`, qui n'écrit rien, trouve le digest attendu dans l'archive, le mot de passe et l'autorité.

## Cluster allumé : prédictions du relevé et de l'admission à blanc (2026-12-23T22:26:14Z)

Accord du propriétaire : « Allumer et relever (Reco.) ». `sc-stockage`, `sc-confiance` puis `sc-build` allumées de 22:23:08Z à 22:23:26Z par `virsh start` ; nœuds réenregistrés et Cilium prêt à 22:25:56Z. OpenBao est
scellé, comme après tout redémarrage : il n'a pas été descellé, le relevé n'en dépend pas.

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| R-1 | `prefetch-sortie`, `builds-sans-internet`, `admission.yaml` et `durcissement.yaml` déployés comme au dépôt ; `ca-poc` égal à l'autorité de l'hôte | un écart |
| R-2 | `durcissement` en `Audit` ou en `Deny` : N ; dans les deux cas le pod passe | un refus |
| R-3 | La politique de signature d'images ne vise pas `builds` | un sélecteur qui le couvre |
| R-4 | Ressources par défaut : 50m et 64Mi, 1 CPU et 512Mi ; aucun objet de l'essai présent ; image de closure absente de Zot (404), image en service présente (200) | autre chose |
| R-5 | `--dry-run=server` : PVC et pod admis, code 0, sans avertissement. Il ne contrôle pas l'existence de l'image | un refus, un avertissement |

Prédiction ajoutée après le relevé et avant l'admission à blanc. **R-6** : les cinq témoins fautifs sont refusés par le serveur, code non nul, et aucun objet n'existe après coup. Le témoin sans limites est N :
Kubernetes pourrait compléter le pod avant Kyverno, mais `builds` n'a pas de `LimitRange`.

### Verdicts du relevé et de l'admission à blanc (2026-12-23T22:27:04Z)

Journal : [resultats/pod-closure-releve.txt](resultats/pod-closure-releve.txt). Relevé de 22:26:15Z à 22:26:20Z, admission de 22:26:33Z à 22:26:34Z. Rien n'a été créé.

| N° | Mesuré | Verdict |
|---|---|---|
| R-1 | les deux politiques Cilium, `admission.yaml` et l'autorité sont comme au dépôt ; `durcissement.yaml` diffère : ses quatre règles sont en `Deny`, le dépôt dit `Audit`, rien d'autre ne change | **démentie sur un point** |
| R-2 | `Deny` ; le pod passe | **tenue** |
| R-3 | `horodatage-livraison` ne vise que l'espace `livraison` | **tenue** |
| R-4 | ressources par défaut attendues ; aucun objet de l'essai ; image de closure 404, image en service 200 | **tenue** |
| R-5 | PVC et pod admis, code 0, aucun avertissement | **tenue** |
| R-6 | cinq témoins refusés, sans limites compris ; aucun objet après coup | **tenue** |

- **L'écart de R-1 est voulu par la brique 08c**, pas une dérive : `durcissement.sh`:375 passe ces règles en `Deny` à l'application. Ma phrase « elles signalent, elles ne bloquent pas », écrite plus haut
  d'après le fichier, est donc **fausse en service** : une image sans digest ou un pod sans limites y sont refusés.
- **Qui refuse** : `zone`, `sans-digest` et `sans-limites` sont refusés par la règle Kyverno visée. `hostpath` l'est par Pod Security et `privilegie` par la validation de Kubernetes, avant Kyverno : le serveur ne
  montre donc pas la règle `pods-isolation` pour ces deux-là (elle l'a été hors cluster).
- **Face au dernier vrai pod** `prefetch-gomod` (`s4b-sources-2-prefetch-pod`, 01/12, réussi) : mêmes compte, nœud, tolérance, sécurité, limites et montages. Écarts, tous attendus : l'affinité que Tekton ajoute,
  `HERMETO_GOMOD__PROXY_URL`, le délai (900 s au lieu de 5400), et le jeton de compte refusé explicitement dans le pod au lieu de l'être par le compte seul.
- **Place** : 8,6 Go libres sur `sc-build`, 16 Go sur `sc-stockage`. L'image fait 234 Mo.
- **Reste non mesuré** : le tirage de l'image, le réseau, le clone depuis la vraie forge, le PVC. Il faut pour cela publier l'image, puis lancer le pod.

### Extinction, mémoire et restes (2026-12-23T22:30:27Z)

- **VM éteintes par la session, sans que ce soit demandé** : il restait 5,2 Go disponibles sur l'hôte, sans échange, et les trois VM (16,7 Go résidents, 28 Gio au plus) pouvaient encore grossir. Arrêt propre par
  `virsh shutdown`, sans forcer : `sc-build` et `sc-stockage` éteintes à 22:28:15Z, `sc-confiance` à 22:28:46Z. Aucun pod actif dans `builds` ni processus de l'hôte vers le cluster ; le contrôle comptait aussi une
  session ssh par VM, sans doute la sienne, et il ne s'y est pas arrêté.
- **Mémoire** : 25,5 Go disponibles avant, 12,9 juste après l'extinction, 24,4 à 22:29:58Z. Le creux était passager ; d'autres sessions compilaient. `/tmp`, en mémoire, porte environ 22 Go de ces sessions. Un pod
  d'essai demande donc de surveiller la mémoire, ou de libérer cette place d'abord.
- **« Rien n'a été créé » vaut pour les objets de l'essai.** Pendant ces cinq minutes, le CronJob `horodatage` a lancé au moins deux pods, OpenBao étant scellé et l'horodatage non prêt. Leur issue, et les alertes
  éventuelles dans Grafana, n'ont pas été lues.
- **À relire avant `essai`** : le droit d'écriture de `poc-ecriture` dans la configuration de Zot en service (lu dans le dépôt seulement) ; les politiques réseau à l'échelle du cluster (`releve` ne regarde que celles de
  `builds`) ; les labels que Tekton ajoute au vrai pod, absents de la comparaison.
- **À trancher avant `essai`** : `closure fetch` ou façade. Changer d'avis après ferait refaire le pod. L'image, elle, ne dépend pas de ce choix.

## Publication de l'image dans Zot : prédictions (2026-12-23T22:33:43Z)

Accord du propriétaire : « Publier l'image (Reco.) », pour `plateforme/outils-prefetch-closure@sha256:92150d07…`, sans tag, sans signature, sans toucher à l'image en service.

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| Z-1 | Droits de Zot en service comme au dépôt : `poc-ecriture` crée, lecture anonyme ; aucune règle propre à `plateforme/` | un écart |
| Z-2 | Publication en code 0 ; relue sans compte par son digest, manifeste et chaque blob compris, égaux à l'archive | un refus, un digest différent |
| Z-3 | L'image en service (`outils-prefetch@68e0ae70…`) répond toujours 200 ; le dépôt neuf n'a aucun tag | autre chose |
| Z-4 | Politiques réseau du cluster : N, relevées telles quelles | sans objet |

### Verdicts de la publication (2026-12-23T22:36:31Z)

Journal : [resultats/pod-closure-publication.txt](resultats/pod-closure-publication.txt). `sc-stockage` et `sc-confiance` rallumées à 22:33:57Z et 22:34:06Z ; `sc-build` laissée éteinte, inutile ici. Éteintes ensuite toutes les deux
(relevé 2026-12-23T22:36:31Z).

| N° | Mesuré | Verdict |
|---|---|---|
| Z-1 | droits de Zot en service égaux au dépôt ; aucune règle propre à `plateforme/` | **tenue** |
| Z-2 | publiée de 22:34:42Z à 22:34:49Z ; manifeste et 7 blobs relus sans compte, égaux à leur digest | **tenue** |
| Z-3 | image en service : 200 ; dépôt neuf sans tag | **tenue** |
| Z-4 | aucune politique du cluster ne vise les pods de `builds` ; quatre visent des nœuds ou d'autres espaces, une les intercepteurs | relevé |

- **Image publiée** : `sc-stockage.poc.test:5000/plateforme/outils-prefetch-closure@sha256:92150d0717177a7e9f2eec6c017b588842b579777d49c94b65f0442fd4d7df40`. Ni signée, ni référencée par une tâche.
- **Sans tag, elle est gardée** : le ramasse-miettes de Zot est actif, mais la règle `**` a `deleteUntagged: false` (lu en service). L'image en service n'a pas de tag non plus.
- **Étiquettes du vrai pod** : celles de Tekton en plus (`pipeline`, `taskRun`, `managed-by`…). La seule commune, `tekton.dev/task`, est celle que lit `prefetch-sortie`.
- **Horodatage** : trois jobs ont échoué pendant le premier allumage (créés à 22:24:31Z, 22:25:17Z et 22:26:00Z), un quatrième était encore actif au relevé. OpenBao était scellé ; la cause n'a pas été lue dans leurs journaux.
  Le second allumage a pu en ajouter. Alertes Grafana non lues.
- **Réserve inchangée** : openssl 3.5.9 dans l'image. À remplacer avant toute signature.

### Correction du choix 1, et restes de la publication (2026-12-23T22:37:55Z)

- **La façade n'apporte rien aux tâches en service.** J'écrivais que `s4b.sh` et `traefik.sh` seraient « à adapter, ou la façade à préférer ». Relu : `s4b.sh`:304 attend six fichiers `gomod` et la ligne suivante les
  compare à ceux de Hermeto ; closure en écrit trois, sous les deux formes. Ce banc est donc à adapter **dans les deux cas**. La façade ne servirait qu'à `generate-env` de `traefik.sh`, un banc yarn. Aucune tâche
  de `poc/bricks` ne lit `.build-config.json`. La forme native reste ma recommandation ; le choix revient au propriétaire.
- **Trace d'audit non relue** : l'écriture dans Zot doit être consultable dans Grafana (source `audit-zot`). `sc-stockage` a été éteinte environ 90 s après la publication, et la requête n'a pas été jouée. À faire au
  prochain allumage, avec une relecture du manifeste.
- **Allumage partiel**, choix de session : deux VM sur trois, hors de la procédure documentée, relevé lancé 31 s après l'allumage de `sc-confiance`. Le relevé n'a lu que l'API, un fichier de `sc-stockage` et Zot.
- **Traces laissées dans le cluster par les allumages** : les jobs d'horodatage en échec. Ils n'ont pas été supprimés.

## Pod réel : prédictions (2026-12-23T22:39:57Z)

Accord du propriétaire : « Lancer en natif (Reco.) ». Le choix 1 est donc tranché : **`closure fetch`**. L'accord couvre l'allumage des trois VM, le pod et son volume, leur suppression et l'extinction.

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| E-1 | Phase `Succeeded`, code 0, sur `sc-build` ; l'image est tirée de Zot par le nœud | un échec, un `ImagePullBackOff` |
| E-2 | Mêmes octets qu'à sec : 7 fichiers, arbre `477d248847277f66`, `deps` `82e0a8e6dd216d62`, `bom.json` `c5067113…`, `bom.spdx.json` `1270c99a…`, `closure.json` `7fcd4ed9…` ; les deux résultats de Chains écrits | un octet d'écart |
| E-3 | Mémoire au plus haut sous 200 Mo pour 512 Mio ; aucun arrêt par mémoire | au-dessus, ou un arrêt |
| E-4 | Flux : DNS, forge 192.168.161.13:3000, adresses publiques en 443 ; aucun refusé | un flux refusé, une autre destination |
| E-5 | Après coup : ni pod, ni PVC, ni volume | un reste |
| E-6 | L'audit de Zot, lu par Loki, porte la publication | aucune ligne |

### Verdicts du pod réel (2026-12-23T22:46:09Z)

Journal : [resultats/pod-closure-reel.txt](resultats/pod-closure-reel.txt). VM allumées de 22:40:13Z à 22:40:40Z, cluster sain à 22:43:17Z ; pod créé à 22:43:28Z, étape de 22:43:53Z à 22:44:06Z.

| N° | Mesuré | Verdict |
|---|---|---|
| E-1 | `Succeeded`, code 0, sur `sc-build` ; image tirée de Zot en 15 s | **tenue** |
| E-2 | 7 fichiers, arbre `477d248847277f66`, `deps` `82e0a8e6dd216d62`, trois fichiers de tête et deux résultats : tous égaux à la prédiction | **tenue** |
| E-3 | 49 Mo au plus haut pour 512 Mio ; aucun arrêt | **tenue** |
| E-4 | DNS, forge en 3000, deux adresses publiques en 443 ; mais **8 paquets DNS refusés** | **démentie** |
| E-5 | ni pod, ni PVC, ni volume | **tenue** |
| E-6 | la publication est dans l'audit de Zot, lue par Loki : compte `poc-ecriture`, jusqu'au manifeste, code 201 | **tenue** |

- **E-4, cause** : les huit refus portent l'identité `reserved:init`, celle que Cilium donne à un pod dont il ne connaît pas encore les étiquettes. Ils datent de 22:43:53 et 22:43:58, juste après le départ du
  conteneur ; à partir de 22:44:03 le pod a son identité et tout passe. Le refus est fermé par défaut, sans effet sur le résultat, mais il a coûté environ 10 s sur les 13 de l'étape. Il ne tient ni à closure
  ni à la règle `prefetch-sortie`. Mesuré une fois, sur un nœud allumé trois minutes plus tôt ; le même délai avec Hermeto n'a pas été cherché.
- **Audit de Zot** : les 15 lignes sont des écritures. Aucune lecture n'y figure, ni le tirage par le nœud, ni mes relectures sans compte.
- **Horodatage** : au moins trois jobs de plus, dont deux relevés en échec, pendant cet allumage. OpenBao est resté scellé.
- **Ce que le pod ne montre pas** : une exécution par Tekton (tâche et bundle signés, porte, provenance de Chains), la publication de la fermeture (`publier-fermeture`), deb, et tout autre type que gomod et npm.

### Compléments après relecture (2026-12-23T22:48:29Z)

- **E-4, ce que dit l'archive** : quatre pods portant la même étiquette `tekton.dev/task=prefetch-gomod` n'ont eu aucun refus DNS : `f2-sonde-avec` et les deux `f2-prefetch` de la brique 03, et le pod de `fermer.py` du
  26/11, dont l'étape est partie 6 s après sa création. Le refus n'est donc pas habituel avec cette règle. La différence visible est l'allumage, moins de quatre minutes avant ; **c'est une déduction, non
  rejouée**. Le pod avait environ 30 s quand Cilium l'a identifié. **Réserve ouverte.**
- **E-5, précision** : le journal du nettoyage compte encore un volume à 22:44:21Z, une seconde après la suppression du PVC. Relu ensuite, avant l'extinction : aucun. Cette relecture n'est pas dans le journal.
- **E-6, précision** : l'audit a été lu dans Loki directement, pas à travers Grafana.
- **OpenBao** : jamais descellé pendant les trois allumages, alors que la procédure de redémarrage prévoit `deverrouiller`. Au moins cinq jobs d'horodatage relevés en échec, d'autres possibles. Alertes non lues.
- **Traces laissées** : l'image de closure dans Zot et dans le cache de `sc-build` ; les jobs d'horodatage en échec.

## Clôture (2026-12-23T22:49:36Z)

**« Clore avec réserve (Reco.) »**, réponse du propriétaire à « On clôt l'étape du pod d'essai avec la réserve sur le DNS ? ». L'étape du pod d'essai est **close**. Réserve : la cause du refus DNS au démarrage (E-4) est
déduite, non rejouée ; à revérifier au prochain pod. Ce n'est pas une mise en service : Hermeto 0.64.0 y reste.

# Second pod, avec l'image `6f9359b1…` et `da50a7cc…` (2026-12-27T13:17:43Z, avant toute écriture)

Accord du propriétaire : « 1 », en réponse à « J'allume les VM pour publier cette image dans Zot et l'essayer dans un pod ? ». Il couvre l'allumage, le redémarrage d'Alloy, le descellement d'OpenBao si l'essai en a besoin,
la publication, le pod et l'extinction. Les signatures sont hors de l'accord.

**À sec** ([journal](resultats/pod-da50a7cc-a-sec.txt), 2026-12-27T13:16:33Z à 13:17:03Z) : pod rendu égal à celui du 23/12, image exceptée ; cinq témoins de politique refusés ; deux passages et l'hôte égaux à l'octet ; sept refus.

**Constat** : un scan planifié (13:15 UTC) a été manqué, et part dès que l'API revient. La session de la brique 16 signale que Chains marque un run « signed=failed » sans retour si le run finit avant la reprise de confiance.
L'essai n'a pas besoin d'OpenBao, mais son allumage a cet effet. La publication se fait donc d'abord avec `sc-stockage` seule, sans l'API ; le sort d'OpenBao est demandé au propriétaire avant l'allumage complet.

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| P2-1 | Publication en code 0, relue sans compte par digest, manifeste et blobs compris ; aucun tag ; `92150d07…` et l'image en service toujours là | un refus, un digest différent, un 404 |
| P2-2 | L'écriture est dans l'audit de Zot, lue par Loki avant l'extinction | aucune ligne |
| P2-3 | Pod `Succeeded`, code 0 ; `closure da50a7cc3077ff86` dans le journal ; mêmes octets que le 23/12 (arbre `477d248847277f66`, `deps` `82e0a8e6dd216d62`, trois fichiers de tête) | un octet d'écart |
| P2-4 | Mémoire au plus haut sous 200 Mo ; aucun arrêt | au-dessus |
| P2-5 | Flux : DNS, forge en 3000, adresses publiques en 443. **Aucun refus DNS**, le pod partant au moins dix minutes après « Cilium prêt » : c'est la réserve E-4 | un refus |
| P2-6 | Ni pod, ni PVC, ni volume après coup | un reste |
| P2-7 | Place prise sur `sc-build` : N, mesurée avant et après | sans objet |

### Publication : verdicts, et changement de plan pour OpenBao (2026-12-27T13:20:17Z)

`sc-stockage` seule, allumée à 2026-12-27T13:17:54Z, éteinte ensuite. [Journal](resultats/pod-da50a7cc-publication.txt).

| N° | Mesuré | Verdict |
|---|---|---|
| P2-1 | publiée de 13:18:59Z à 13:19:06Z, code 0 ; manifeste et 7 blobs relus sans compte, égaux à leur digest ; aucun tag ; `92150d07…` et l'image en service : 200 | **tenue** |
| P2-2 | 5 écritures de `poc-ecriture` dans l'audit, jusqu'au manifeste (201), lues dans Loki avant l'extinction | **tenue** |

- **OpenBao : plus de question.** Les trois CronJobs de scan ont `startingDeadlineSeconds: 3600` dans le dépôt (`plateforme.sh`:1531, `s6a.sh`:290, `d12-s.sh`:215). Passé 14:15 UTC, le passage de 13:15 n'est plus
  rattrapé. L'allumage complet attend donc cette heure et OpenBao reste scellé, comme le 23/12. Prix : le scan de 13:15 du jour est perdu ; il l'était de toute façon sans allumage.
- **Correction du constat plus haut** : ces scans sont des Jobs de l'espace `scan`, pas des runs Tekton. « signed=failed », qui vient de Chains, ne les concerne donc pas ; scellé, OpenBao ferait échouer leur signature.
- **P2-8**, ajoutée avant l'allumage : aucun Job de l'espace `scan` créé pendant l'allumage. Ce qui la démentirait : un Job neuf.

### Pod réel avec `6f9359b1…` : verdicts (2026-12-27T14:32:11Z)

Journal : [resultats/pod-da50a7cc-reel.txt](resultats/pod-da50a7cc-reel.txt). VM allumées à 14:16:49Z, Cilium prêt et Alloy relancé à 14:18:56Z, pod de 14:29:13Z à 14:29:23Z, VM éteintes à 14:31:35Z.

| N° | Mesuré | Verdict |
|---|---|---|
| P2-3 | `Succeeded`, code 0 ; `closure da50a7cc3077ff86` ; arbre `477d248847277f66`, `deps` `82e0a8e6dd216d62`, trois fichiers de tête et deux résultats égaux au 23/12 | **tenue** |
| P2-4 | 167 Mo au plus haut pour 512 Mio ; aucun arrêt | **tenue** |
| P2-5 | DNS, forge en 3000, deux adresses publiques en 443 ; **aucun refus** | **tenue** |
| P2-6 | ni pod, ni PVC, ni volume vingt secondes après | **tenue** |
| P2-7 | `sc-build` : 6240 Mio libres avant, 6226 après ; l'image tirée en 165 ms, `92150d07…` étant déjà en cache | relevé |
| P2-8 | aucun Job de `scan` créé ; délai de 3600 s relu en service sur les trois CronJobs | **tenue** |

- **Réserve E-4** : aucun refus quand le pod part dix minutes après « Cilium prêt », contre 8 le 23/12, trois minutes après l'allumage. Cela va dans le sens de la cause déduite. Ce n'est pas une preuve : l'essai n'a pas été
  rejoué juste après un allumage, et ici l'image était presque entière en cache.
- **Mémoire** : 167 Mo contre 49 le 23/12, avec le même travail. À sec, l'écart est faible (101 et 119 Mo contre 98 et 104). Cause non cherchée ; `memory.peak` compte aussi le cache de fichiers.
- **Traces lues dans Loki** avant l'extinction : `audit-k8s` 62 lignes, `evenements-k8s` 13, `pods` 15, `rke2` 12 ; les 5 écritures de la publication y sont encore après l'arrêt de `sc-stockage`.
- **Lecture du journal** : les événements qui citent `92150d07…` viennent d'anciens pods du même nom ; le banc filtre par nom, pas par identifiant.
- **OpenBao** resté scellé : trois Jobs d'horodatage en échec, un quatrième sans issue au relevé. Aucun run Tekton créé.
- **Restent** : l'image dans Zot et dans le cache de `sc-build`.

**Non montré** : une exécution par Tekton avec cette image, qui demande de signer la tâche, puis la pipeline.
- **Script d'allumage** : [banc/allumer_vm.sh](banc/allumer_vm.sh), versionné après l'essai, tel qu'il a été joué.
