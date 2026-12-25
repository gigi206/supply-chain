# publier-fermeture pour closure : la version 2 déjà signée suffit-elle ? (cadrage, 2026-12-24T09:05:26Z)

Écrit **avant** le banc et toute mesure. À sec, sur l'hôte : ni cluster, ni vrai Zot, ni liste revue, ni signature.

## Ce qui a changé

Ce dossier disait jusqu'ici qu'il fallait une variante de `publier-fermeture`, un second pod et une signature. C'était écrit sans avoir relu [`publier-fermeture.v2.signee.yaml`](../fermetures/tache/publier-fermeture.v2.signee.yaml),
faite le 26/11 pour `fermer.py` (décision du propriétaire « A : couche »).

**Relevé**
- La version 2 est acceptée par `taches.pub`. Tekton l'a vérifiée et lancée le 27/11 (PipelineRun `sans-hermeto-prefetch-1`, README des fermetures).
- Elle publie **tous** les fichiers de la fermeture ; la version 1, en service, écarte le seul `bom.json`.
- Son bundle `da8ba68a…` n'est **pas** dans la liste revue de la branche principale (seule `7fa92ad3…` y est). Sa présence dans Zot depuis le rejeu de zéro du 01/12 n'a pas été relue.
- La lister, c'est l'admettre pour **toute** fermeture, deb et rpm compris (erratum du README des fermetures).
- Elle ne lit pas `closure.json` : elle n'a **aucune garde** contre une fermeture avec des refus. Le tri des avis demande cette garde.

## Prédictions

| N° | Prédiction | Démentie par |
|---|---|---|
| **PF-1** | La sortie de closure rejouée sur l'hôte a les trois empreintes du pod du 23/12 (`bom.json` `c5067113…`, `bom.spdx.json` `1270c99a…`, `closure.json` `7fcd4ed9…`) | une empreinte différente |
| **PF-2** | Le script de la version 2, pris dans le fichier signé, publie 7 couches dans un Zot jetable ; deux passages, même digest ; arbre relu par `oras pull` égal à l'octet. La version 1 en publie 6 : tout sauf `bom.json` | un digest, une couche ou un octet d'écart |
| **PF-3** | Aucun chemin sous `deps/gomod` ou `deps/npm` des sorties de closure gardées sur l'hôte ne contient d'espace, de « : » ni de `*?[`, que le script ne supporterait pas. Témoin : un nom avec espace fait échouer la publication, il n'est pas perdu en silence | un tel chemin ; un témoin publié |
| **PF-4** | Les assemblages signés de `preparer-deb` et `preparer-rpm`, sans réseau, donnent avec l'arbre relu les mêmes entrées, à l'octet, qu'avec la fermeture de Hermeto ; la compilation de la voie image (`construire-image`) donne le même binaire | un échec, un octet d'écart |
| **PF-5** | Une fermeture avec un refus (`go.sum` modifié, closure en code 2) est **publiée** par la version 2, code 0 : c'est ce que la garde couvrirait | un refus de la version 2 |
| **PF-6** | Une garde d'une ligne, avec le `grep` de busybox et sans changer d'image, refuse cette fermeture et laisse passer la saine | l'inverse |
| **PF-7** | Pour une fermeture **sans** `bom.json` (forme des sorties deb et rpm), les versions 1 et 2 publient le même digest | deux digests |
| **PF-8** | Le contrôle de `s4b.sh`:304 (« 8 6 1 ») échouerait avec closure : « 7 3 1 ». C'est un banc de la brique 06, pas un service | un autre compte |

**Portée du risque de PF-5** : dans la pipeline, une étape de prefetch qui sort en code 2 arrête le run avant `publier-fermeture`. La garde serait une seconde barrière, pas la première.

**Ce que ce banc ne montrera pas** : Tekton, la porte, Chains, le vrai Zot, l'image `outils-horodatage` elle-même (remplacée par le même busybox que le banc du 26/11 et l'oras de mise), et l'image `outils-prefetch` des assemblages (remplacée par celle de closure).

## Verdicts (2026-12-24T09:07:27Z)

**PF-1 à PF-8 tenues.** Banc : [banc/publier_fermeture.sh](banc/publier_fermeture.sh) et [.py](banc/publier_fermeture.py) ; journal : [resultats/publier-fermeture-1.txt](resultats/publier-fermeture-1.txt), 19 contrôles et 12 dans la partie publication, 0 écart.

| N° | Mesuré |
|---|---|
| PF-1 | Les trois empreintes du pod du 23/12 sont retrouvées |
| PF-2 | Version 2 : 7 couches, `7959d4bb…` deux fois, arbre relu égal à l'octet. Version 1 : 6 couches, **sans** `bom.json` mais **avec** `bom.spdx.json` et `closure.json` |
| PF-3 | 0 chemin gênant sur 644 (23 sorties gardées) ; le motif reconnaît ses 7 témoins ; un nom avec espace fait échouer la publication |
| PF-4 | Entrées égales à celles de Hermeto : deb 47 fichiers, rpm 43 ; binaire de la voie image identique (`8fa4934e…`) |
| PF-5 | La version 2 publie la fermeture refusée, code 0 |
| PF-6 | La garde d'une ligne refuse la fermeture refusée, et ne change pas le digest de la saine |
| PF-7 | Sans `bom.json`, versions 1, 2 et brouillon : même digest. La version 2 journalise seulement « can't open bom.json » |
| PF-8 | « 7 3 1 » |

**Lu** : closure rend le code 2 dès qu'un refus existe (`cmd/closure/fetch.go:201`) ; `prefetch-gomod` l'appelle sous `set -eu` ; les pipelines lancent la publication après elle (`runAfter: [prefetch]`), sans `onError`. Un refus arrête donc le run avant la publication.
La garde ne servirait que si cette première barrière cédait. L'arrêt du run par Tekton après un code 2 est déduit de cette lecture, non mesuré avec closure.

**Conséquence** : la version 2 convient à closure **sans signature de plus, mais pas sans geste** : son bundle `da8ba68a…` est à relire ou à republier dans Zot (il se refait au même digest, mesuré dans un Zot jetable avec `TZ=Europe/Paris`), puis à inscrire dans la liste revue,
ce qui l'admet pour toute fermeture. Chacun demande un accord. Une version 3 passerait par les mêmes gestes, plus un pod d'essai et une signature. Dans les deux cas, `prefetch-gomod` signée le 24/12 ne change pas. Restent deux choix du propriétaire.
1. **La garde** : le tri validé dit que `publier-fermeture` « devra » refuser une liste `refused` non vide. Prendre la version 2 telle quelle, c'est y renoncer ; l'ajouter, c'est une version 3, avec son pod d'essai et sa signature.
2. **« A : couche »** portait sur le `bom.json` de `fermer.py`. Pour closure, trois fichiers seraient publiés : `bom.json`, `bom.spdx.json`, `closure.json`.

**Précisions sur PF-4** : la voie image est la commande `go build` de `construire-image` jouée avec le Go de l'image de closure, sans BuildKit ni l'image de build ; elle est comparée à elle-même, pas à l'image en service. Les pas `entrees` des `preparer-*` sont lus, pas joués ;
aucun de leurs contrôles ne porte sur la racine de la fermeture applicative.

**Écart à corriger à la mise en service** : `s4b.sh`:304 et la ligne suivante (fichiers gomod égaux à ceux de F2) sont écrits pour Hermeto.

# Version 3, avec la garde (2026-12-24T09:16:14Z)

Décision du propriétaire : « Ajouter la garde (Reco.) ». Elle couvre la préparation à sec. **Le pod d'essai, qui écrit dans Zot et demande d'allumer les VM, puis la signature, le bundle et la liste revue demandent chacun un accord.**

**Objet** : `pod/publier-fermeture.closure.yaml`, version 2 plus **une ligne** dans le script, juste après l'entrée dans le dossier de la fermeture. Même nom de tâche, même image `outils-horodatage@c7bebae2…`, mêmes montages, mêmes résultats.
- `closure.json` présent et liste `refused` non vide, ou fichier illisible : code 1, rien n'est publié.
- `closure.json` absent (fermetures deb, rpm, Hermeto) : la garde ne dit rien, comme aujourd'hui.

**Relevé avant d'écrire** (déjà vu, donc pas une prédiction) : sur les 23 sorties de closure gardées sur l'hôte, le motif de la garde et `jq` disent la même chose, 13 sans refus et 10 avec. L'image `c7bebae2…` a une copie locale complète, tirée de Zot le 26/11 : le banc jouera donc **la vraie image**.

**Deux pods d'essai**, nus, comme le 26/11 :
- **garde** : fermeture avec refus, posée dans un volume éphémère ; la tâche doit refuser, sans contacter Zot ;
- **publier** : volume laissé par le pod `prefetch-gomod`, monté en lecture seule ; la tâche publie dans `builds/fermetures/essai`, dépôt d'essai déjà utilisé le 26/11.

## Prédictions de la version 3, sur l'hôte

| N° | Prédiction | Démentie par |
|---|---|---|
| **PG-1** | Face à la version 2 signée, hors signature et champs vides, une seule ligne change, ajoutée | un autre écart |
| **PG-2** | `PF-2`, `PF-6` et `PF-7` rejoués avec le vrai fichier : digest `7959d4bb…` pour la fermeture saine, refus pour l'autre, digest inchangé sans `closure.json` | un écart |
| **PG-3** | Neuf `closure.json` abîmés (vide, tronqué, d'une seule ligne, `refused` absent, `null`, un refus, deux refus, motif caché dans une raison, fichier illisible) : tous refusés | un seul publié |
| **PG-4** | Les pods rendus, joués par podman avec la **vraie image** et un Zot jetable portant les droits de `zot.json` et le compte `poc-fermetures` (mot de passe jetable) : garde, code 1 et aucune requête reçue par Zot ; publier, code 0 et `7959d4bb…` | un autre code, digest, ou une requête |
| **PG-5** | Même Zot : `poc-fermetures` ne peut ni poser un tag, ni écrire hors de `builds/fermetures/` | une écriture admise |
| **PG-6** | Les règles Kyverno du dépôt admettent les deux pods, et refusent les mêmes témoins que le 23/12 (hostPath, privilégié, sans zone, sans digest, sans limites) | un pod refusé, un témoin admis |

## Verdicts de la version 3 sur l'hôte (2026-12-24T09:21:07Z)

**PG-1 à PG-6 tenues, 0 écart.** Journaux : [publier-fermeture-2.txt](resultats/publier-fermeture-2.txt) (43 contrôles) et [pod-publier-hote.txt](resultats/pod-publier-hote.txt) (28 contrôles).

- **PG-1** : une ligne ajoutée, rien d'autre. **PG-2** : `7959d4bb…`, comme la version 2 ; sans `closure.json`, même digest que les versions 1 et 2.
- **PG-3** : les neuf cas abîmés sont refusés, dont le fichier illisible, joué avec l'utilisateur 65532 dans la vraie image. **Limite** : un `closure.json` tronqué **après** sa liste `refused` vide passerait ; la garde lit la liste, pas l'intégrité du fichier.
- **PG-4** : vraie image `c7bebae2…`. Garde : code 1, **0 requête** reçue par Zot. Publication : code 0, `7959d4bb…`, 12 Mo de mémoire.
- **PG-5** : écriture par digest 201 ; tag 403 ; hors de `builds/fermetures/` 403 ; sans compte 401. **PG-6** : deux pods admis, cinq témoins refusés.
- `script-0` de la version 3 : `d9743d3a37ad2d308775eaa7bd08fc8381708e315ffb3a9d6166845c535fcd44`.

## Pod d'essai dans le cluster : prévu, **sur accord**

**Ce qui serait écrit**
- Dans le cluster, pour un temps : un volume et trois pods de `builds` (`essai-prefetch-closure`, égal à celui du 23/12, puis `essai-publier-garde` et `essai-publier-closure`), supprimés à la fin.
- Dans Zot, **définitivement** : un manifeste sans tag et ses 7 couches, dans `builds/fermetures/essai`, le dépôt d'essai du 26/11.
- Rien dans la liste revue, aucune signature, aucun bundle. Les VM sont allumées puis éteintes sans forcer ; OpenBao n'est pas descellé.
- **Effet de bord de tout allumage** : des jobs d'horodatage échouent tant qu'OpenBao est scellé (relevé du 23/12) ; ils restent dans le cluster.

**Pods de l'accord**, épinglés dans [pod_publier.sh](banc/pod_publier.sh), qui refuse d'en créer un autre : `essai-publier-garde` `07d41d7537f497c8…`, `essai-publier-closure` `7b4f41161dd8da96…`. `pod_closure.sh essai` refuse un dossier qui porte déjà un essai.

**Relevés promis au prochain allumage** : image `92150d07…` relue blob par blob (`image_relue`), traces de sa publication dans Loki (`pod_closure.sh audit`), jobs d'horodatage (`releve_zot`). Les alertes Grafana se lisent avec un compte : hors de ce passage.

**Ordre** : relevés, admission à blanc, pod `prefetch-gomod`, garde, publication, nettoyage. Le premier pod écrit ses journaux dans `DOSSIER_POD=~/.cache/supply-chain-argo-l3/remplacant-go/pod-prefetch-2` : le dossier du 23/12, lu par `signature_tache.sh`, n'est pas touché.

| N° | Prédiction | Démentie par |
|---|---|---|
| **PH-1** | Relevé : état en service comme au dépôt, `outils-horodatage` présente (200), digest prévu absent (404). Le bundle `da8ba68a…` de la version 2 : N | un écart |
| **PH-2** | Admission à blanc des deux pods : code 0 | un refus |
| **PH-3** | `prefetch-gomod` : mêmes octets que le 23/12. **Refus DNS des dix premières secondes** : N. Le pod part **au moins dix minutes après « Cilium prêt »**, heure notée : s'il est encore refusé, le démarrage récent du cluster n'est pas la cause | des octets différents |
| **PH-4** | Garde : pod `Failed`, code 1, raison affichée, aucun flux vers Zot | un manifeste écrit, un autre code |
| **PH-5** | Publication : pod `Succeeded`, `7959d4bb…`, 7 couches relues sans compte, tags du dépôt inchangés | un écart |
| **PH-6** | Après nettoyage : aucun objet de l'essai | un reste |

**Ce que ces pods ne montreront pas** : Tekton, la porte, Chains, et l'arrêt d'une pipeline après un refus de closure.

**À savoir**
- Les étapes de cluster de `pod_publier.sh` n'ont jamais été jouées ; celles de `pod_closure.sh` portaient deux défauts avant leur premier usage.
- La garde dépend de la mise en forme exacte de `closure.json`. Si closure la change, la garde refuse tout : rejouer ce banc à chaque nouveau binaire.
- La publication des trois fichiers de closure était annoncée dans la question du 24/12, dans la suite de « A : couche » ; elle n'a pas fait l'objet d'une décision séparée.
- `publier-fermeture-2.txt` vient du banc au commit `06fab6d8` ; seule une ligne d'affichage a changé depuis.

## Cluster allumé : relevé et admission à blanc (2026-12-24T09:53:38Z)

Réponse du propriétaire : « Allumer », puis « continue ». La session l'a lue comme l'accord d'allumer, de relever et de tester l'admission à blanc. **Aucun pod créé, rien d'écrit dans Zot** : ces deux gestes n'étaient pas nommés. VM démarrées de 09:43:53Z à 09:44:10Z, Cilium prêt sur les trois nœuds à **09:46:39Z**.
Journaux : [pod-publier-releve.txt](resultats/pod-publier-releve.txt), [pod-publier-admission.txt](resultats/pod-publier-admission.txt).

| N° | Mesuré | Verdict |
|---|---|---|
| PH-1 | Image `outils-horodatage` 200, digest prévu 404, dépôt d'essai avec le seul tag `chains`, droits de Zot comme au dépôt. Un écart, déjà vu le 23/12 et voulu par la 08c : les quatre règles de `durcissement.yaml` sont en `Deny`, le dépôt dit `Audit` | **tenue**, à cet écart connu près |
| PH-2 | Admission à blanc : les deux pods, le premier pod et son volume admis, code 0 ; cinq témoins refusés | **tenue** |

- **Bundle `da8ba68a…` de la version 2 : 404.** Il a disparu de Zot, sans doute au rejeu de zéro du 01/12. Sans effet, la version 3 le remplace.
- **Image de closure `92150d07…`** : manifeste et 7 blobs relus, égaux à leur digest.
- **Une seule politique réseau** de `builds` vise les pods de publication : `builds-sans-internet`.

**Trace d'audit : 20 lignes de Zot manquent dans Loki.** Le fichier `/var/log/zot/audit.log` et la source `audit-zot` de Loki ont le même compte pour chaque jour du 05/12 au 18/12 ; le 23/12, le fichier a 20 lignes et Loki aucune. Alloy a pourtant avancé jusqu'à la fin du fichier.
- **Relevé** : à l'arrêt des VM, Alloy a journalisé « final error sending batch, no retries left, dropping data ». Une perte à l'arrêt est probable, **non prouvée** pour ces 20 lignes.
- **La publication du 23/12 reste consultable dans Grafana** par la source `journal` (compte, chemin, heure), et le fichier d'audit est intact.
- Rien n'a été modifié : la journalisation relève de la 19b, sur la branche principale.

| N° | Prédiction ajoutée avant l'essai | Démentie par |
|---|---|---|
| **PH-7** | Les écritures de l'essai apparaissent dans la source `audit-zot` de Loki **avant** l'arrêt des VM, au compte `poc-fermetures` ; on n'éteint qu'après les avoir lues | aucune ligne au bout de deux minutes |

## Pods d'essai joués (2026-12-25T10:27:32Z)

Accord du propriétaire : « Lancer les pods (Reco.) », le 24/12, pour les trois pods et l'écriture définitive. Journal : [pod-publier-reel.txt](resultats/pod-publier-reel.txt).

**Entre l'accord et l'essai.** Le 24/12, l'hôte a manqué de mémoire pendant le banc de la brique 16 : le noyau a tué la VM sc-confiance à 10:01:49Z ; le propriétaire dit avoir éteint les VM ; un arrêt propre a été lu pour sc-stockage, pas cherché pour sc-build. Rallumage accordé par lui (« tu peux les rallumer »). VM rallumées le 25/12 de 10:12:40Z à 10:12:51Z, trois Cilium prêts à **10:16:00Z**. Relevé, image relue et admission à blanc refaits : contrôles communs identiques au 24/12, comparés par `diff` hors heures ; les droits de Zot, oubliés avant l'essai, ont été relus après (10:29:51Z), comme au dépôt. etcd répond, et les avertissements de Zot au démarrage sont ceux des démarrages précédents.

| N° | Mesuré | Verdict |
|---|---|---|
| PH-3 | `prefetch-gomod` : `Succeeded` ; `deps/`, `bom.json`, `bom.spdx.json` et `closure.json` aux empreintes du 23/12. Départ à 10:26:11Z, dix minutes après Cilium : **aucun refus DNS** (8 le 23/12) | **tenue** |
| PH-4 | Garde : pod `Failed`, code 1, raison affichée, aucun résultat écrit, aucun flux vers Zot. Loki, source `journal` : 0 requête reçue par Zot pendant la garde, 31 lignes sur `builds/fermetures` pendant la publication | **tenue** |
| PH-5 | Publication : `Succeeded`, `7959d4bb…` comme prédit, 7 couches relues sans compte, tags inchangés (`["chains"]`) | **tenue** |
| PH-6 | Ni pod, ni PVC, ni volume de l'essai, relu à 10:27:18Z | **tenue** |
| PH-7 | 15 écritures du compte `poc-fermetures` dans la source `audit-zot` de Loki, dont le manifeste, lues à 10:27:00Z, VM allumées | **tenue** |

**Portée**
- **La version 3 tient dans le cluster**, en pod simple. Elle n'est **ni signée, ni publiée en bundle, ni inscrite dans la liste revue** : aucun PipelineRun ne l'a jouée.
- **Refus DNS au démarrage** : absents avec dix minutes d'attente. Un seul essai : cela appuie le démarrage récent du cluster comme cause, sans la prouver.
- **Image non retirée de Zot ce jour-là** : elle était en cache sur sc-build. Les événements « Pulling » et « 15.034s » du journal sont ceux du pod du 23/12 (uid `1c5c9fe7`), restés dans le cluster. L'image dans Zot est couverte par sa relecture octet par octet.
- **Garde sans flux** : le même relevé Hubble voit 14 flux vers Zot pour le pod de publication ; il sait donc les voir.
- **La fermeture `7959d4bb…` reste dans Zot**, sans tag, dans `builds/fermetures/essai`.
- **Audit perdu du 23/12** : toujours probable à l'arrêt des VM. Ici, les traces ont été lues avant d'éteindre.

## Signature de la version 3 : répétition prévue, avant tout accord

Même méthode que pour `prefetch-gomod` ([cadrage-signature-tache.md](cadrage-signature-tache.md)) : [signature_publier.sh](banc/signature_publier.sh) `repetition`, sur l'hôte, **deux clés jetables**, un Zot jetable, `KUBECONFIG=/dev/null`. La clé des tâches n'est pas lue. Le mode `signer` refuse de partir sans `ACCORD` ni empreintes épinglées. Prédictions écrites avant de jouer.

| N° | Prédiction | Démentie par |
|---|---|---|
| **SP-1** | Témoins : les versions 1 et 2 acceptées par la clé publique des tâches, refusées par une clé jetable | un autre verdict |
| **SP-2** | Version 3 signée par la clé a : acceptée par a, refusée par b et par la clé des tâches ; mêmes octets hors signature sous a et sous b | un écart |
| **SP-3** | Digest de l'image changé, garde retirée, garde affaiblie : trois fois refusée | une seule acceptée |
| **SP-4** | La tâche signée est ce qu'ont joué les deux pods du 25/12 : script `d9743d3a…`, image, variables, montages, contexte de sécurité | un champ différent |
| **SP-5** | Bundles refaits dans un Zot jetable : `7fa92ad3…` (version 1), `da8ba68a…` (version 2) ; deux poussées de la version 3 au même digest | un autre digest |

**Répétition jouée** (2026-12-25T10:30:27Z, puis empreintes épinglées) : **SP-1 à SP-5 tenues**, 37 contrôles, 0 écart(s). Journal : [signature-publier-repetition.txt](resultats/signature-publier-repetition.txt).
**Objet de l'accord** : `pod/publier-fermeture.closure.yaml` rendu avec l'image `c7bebae2…`, sha256 `5d8acfbf…` ; signée, hors ligne de signature : `42a5d128…`. `signer` exige ces deux empreintes et s'arrête sans `ACCORD`.
**Ce que la signature ne fait pas** : ni bundle publié, ni liste revue, ni mise en service. Y inscrire la version 3 l'admettrait pour toute fermeture, deb et rpm compris ; c'est une décision à part.

**Extinction du 25/12** : après le message de fin du banc de la brique 16, et aucun objet `essai-p*` ni `essai-u24*` relu dans `builds` à 10:33:48Z. Arrêt sans forcer : sc-build fermée à 10:33:56Z, sc-stockage à 10:34:05Z, sc-confiance lue fermée à 10:35:38Z.

**Signature réelle (2026-12-25T11:06:06Z).** Réponse du propriétaire : « 1 », à la question « Est-ce que je signe `publier-fermeture` version 3 avec la clé des tâches ? », choix 1 « Signer la version 3 (Reco.) ». 37 contrôles, 0 écart ; relue à part par `taches.pub` : acceptée. Journal : [signature-publier-reelle.txt](resultats/signature-publier-reelle.txt).
- Fichier : [publier-fermeture.closure.signee.yaml](pod/publier-fermeture.closure.signee.yaml), sha256 `582b4299a321f70a0eadbf1880681302851588c3e4b8ee765601665281b3c1b4`.
- Bundle prévu (`TZ=Europe/Paris`) : `sha256:0765bf9886388b8e7929238f53e80486ea7bc38b574de8846f639723c47e2db0`, **ni publié ni inscrit**.
- À signer de nouveau si le script ou l'image change.
