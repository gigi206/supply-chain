# Brique 21 : applications déclarées (ouverte le 29/12/2026, CLOSE le 30/12/2026 avec réserves)

Mise en œuvre de l'[ADR 0007](../../../docs/adr/0007-constructions-agnostiques.md) (Proposé) : construire autre chose que `sample-app`, à partir d'une déclaration. Exigence du propriétaire du 10/11/2026 : « on doit pouvoir build n'importe quel projet dans n'importe quel langage ».

## Ouverture

Ouverte sur « Ce que tu veux », verbatim (2026-12-29T14:13:42Z), à la question « Quel chantier ouvre-t-on ? » ([fiche](../16-matrice-complete/resultats/chantier-suivant-question.md)). La session a pris le choix qu'elle recommandait, le 1. Le propriétaire avait placé ce chantier « après la brique 16 » le 10/12.

Cette réponse ouvre **la note de cadrage, rien de plus** : ni téléchargement, ni construction, ni VM, ni objet dans le cluster, ni signature. Elle ne tranchait aucun des choix ci-dessous. **Écart** : l'inscription au plan (numéro 21, ligne du README racine, 0,7 pw) dépassait cette note ; le seuil et l'estimation ont été validés ensuite. Temps relevé dans [`chrono.tsv`](resultats/chrono.tsv).

## Seuil

**Validé** par le propriétaire (« 1 », verbatim, 2026-12-29T16:35:48Z), avec caddy en image et l'estimation de 28 h : « Valides-tu caddy en image, avec ce seuil et cette estimation ? ».

1. Une application réelle, autre que `sample-app`, est construite en image par la plateforme depuis une déclaration approuvée, admise par la porte avec tous ses contrôles, et rejouée au bit près dans le domaine de replay.
2. Une image construite depuis une autre source que celle de la déclaration approuvée est refusée (test négatif). Il ne dit rien de la recette employée (choix 2, vérification 2).

Le rejeu devait suivre la règle des 24 h (docs/01, §4). **Le propriétaire a levé ce délai pour caddy le 30/12** (« Ne tiens pas compte du délai de 24h », verbatim, 2026-12-30T21:46:19Z, puis « 2 », 2026-12-30T21:46:57Z, « Lever le délai et pousser »), moins d'une heure avant son échéance. La règle du projet ne change pas pour le reste.

Hors du seuil : rpm et deb de cette application, autres langages, ressources Kubernetes dédiées et contrôleur.

## Ce qui existe

**Une étude du 10/12**, hors git : un modèle (`Application`, `Component`, `Target`, `PipelineCatalog`, `Snapshot`, `Release`, noms en anglais) confronté à 17 applications réelles. Elle relève 61 points. C'est une lecture de fichiers de packaging à un instant donné : **aucun build n'a été tenté**, et ses dernières corrections n'ont pas été relues.

**Relue le 29/12 face au dépôt**, avec deux écarts :

- **« caddy, rien de neuf requis » est faux pour l'image.** La formule vient du plan qui accompagnait l'étude, le 10/12. La voie image est écrite pour `sample-app` (tableau ci-dessous). Le binaire de caddy est classé « oui » par l'étude, mais la plateforme n'a pas de sortie « binaire ».
- **Elle ne cite pas l'ADR 0007** (cherché dans ses deux rapports), qui fixe déjà l'exigence, les sorties multiples et le principe « le code source du projet n'est jamais modifié ; tout ce que la plateforme ajoute vit hors du dépôt du projet ».

## Ce qui est propre à sample-app dans la voie image

Lu dans le dépôt le 29/12 ; le cluster n'est pas relu. Inventaire **non exhaustif** : `sample-app` cherché dans les politiques de la 08 et de la 07a, plus les fichiers cités.

| Endroit | Constat | Effet pour une autre application |
|---|---|---|
| [`construire-image.yaml`](../08-trust-plane/politique/taches/construire-image.yaml) | Le Dockerfile de la 04 est **inscrit dans la tâche signée**, avec son sha256 ; il compile la racine du dépôt et fixe la version | Une tâche signée par application, ou une recette passée en entrée (choix 2) |
| [`preparer-entrees.yaml`](../08-trust-plane/politique/taches/preparer-entrees.yaml) | `web-dist` est obligatoire et vient de l'hôte | À rendre facultatif : nouvelle tâche à signer |
| [`gabarit-sample-app.yaml`](../08-trust-plane/politique/gabarit-sample-app.yaml), déclencheur | Nom de pipeline et dépôt `workspace/sample-app` en dur | Un gabarit, un déclencheur et un rattrapage de plus, avec leurs droits (déjà fait pour le deb, additif de l'ADR 0007 du 11/11) |
| [`replay.sh`](../10-independent-replay/replay.sh) | Dépôt git et dépôt de VSA de `sample-app` en dur | À paramétrer |
| Scan (07a) | Un CronJob par artefact | Un CronJob de plus |
| [`porte.rego`](../08-trust-plane/politique/porte/porte.rego) | Juge toute construction par `construire-image` avec une fermeture `gomod` ; ne nomme pas `sample-app` | Aucun changement vu à la lecture pour une image Go, non mesuré. Nouveaux bundles à inscrire dans la liste revue |
| Forgejo (01) | `preparer-entrees` refuse tout dépôt hors du Forgejo de la plateforme | Un miroir et un fork `workspace/` de caddy, avec leurs droits |

**Le nom de la tâche porte la sécurité.** La coupure réseau ([`construction-sans-sortie.yaml`](../08-trust-plane/politique/construction-sans-sortie.yaml), ligne 16) et la règle Kata de la porte reconnaissent une construction au nom `construire-image` (la porte accepte aussi le dépôt du bundle). Une tâche nommée autrement échapperait à la coupure réseau, et la porte n'exigerait plus Kata : mesuré le 29/12 pour la règle Kata (cas N1), lu sur le label pour la coupure (L2). L'admission du cluster exige toujours Kata d'un pod privilégié ([`admission.yaml`](../08-trust-plane/politique/admission.yaml)). Une tâche propre à une application doit donc garder ce nom, avec un autre digest.

La **source attendue** (dépôt et commit) est donnée à la porte par le script, jamais lue dans la provenance jugée (docs/02, ligne 195 ; mesuré en J8 de la 08). C'est ce principe que la déclaration ne doit pas casser.

## Choix à trancher, dans l'ordre

Un choix par question. Les recommandations sont des avis, sans mesure.

Les choix 3 et 4 ne changent rien aux étapes A à D pour une image de caddy construite depuis git : ils restent **non tranchés**, sans effet sur le seuil, et se poseront avec la première application qui les exige. Les choix 1, 2 et 5 sont tranchés ; il reste à demander l'accord de téléchargement de l'étape B.

### 1. Où vit la déclaration, et qui l'approuve

**Tranché : (a)**, un fichier dans ce dépôt, appliqué par les scripts (« 1 », verbatim, 2026-12-29T14:18:29Z, sur la question « Où veux-tu que vive la déclaration d'une application ? »).

Si une équipe écrit elle-même la source que la porte doit exiger, elle choisit ce sur quoi elle est jugée : la porte ne prouve plus rien.

- **(a) Un fichier dans ce dépôt, appliqué par les scripts (recommandé pour le PoC).** Approuver, c'est l'accord du propriétaire puis le commit, comme pour les pipelines d'aujourd'hui. Compatible avec « Garder les scripts » (18/11). **Ce qui refuse** : le script, si le fichier diffère de sa version commitée ; la porte, si l'image vient d'un autre dépôt ou d'un autre commit que ceux du fichier. Limite : un seul administrateur. Cela protège d'une erreur ou d'une source substituée, **pas d'un administrateur malveillant**.
- (b) Un dépôt dédié dans le Forgejo de la plateforme, branche protégée et demande de fusion. Plus proche d'un usage par des équipes. **Ce qui refuse** : Forgejo, pour un envoi direct sur la branche protégée, puis la porte. Mais dans le PoC c'est la même personne des deux côtés, l'administrateur peut contourner la protection, et le dépôt disparaît à chaque rejeu de zéro.
- (c) Des objets écrits directement dans le cluster par les équipes. Déconseillé : c'est le défaut décrit ci-dessus, rien ne refuse une déclaration changée par son auteur.

Choisir (a) ne ferme pas (b) : le format du fichier serait le même.

### 2. Où vit la recette (le Dockerfile)

**Tranché : (a)**, une tâche signée par application, pour la première (« Suis l'advisor », verbatim, 2026-12-29T15:49:50Z ; l'avis du conseiller, demandé par le propriétaire, venait de lui être rapporté). Cet accord fixe le principe : il n'autorise ni signature, ni tâche, ni allumage des VM.

**À rouvrir** à la deuxième application, ou au plus tard quand les ressources Kubernetes et le contrôleur arrivent : le coût de (a), par application et par montée de Go, ne tient pas face à l'exigence « n'importe quel projet dans n'importe quel langage ». Une fois sa règle de porte écrite, (b) serait aussi la seule des deux à lier la recette à l'application. *Note du 31/12/2026* : inexact, une règle peut aussi lier avec (a) ; voir le [cadrage de la deuxième application](../22-deuxieme-application/README.md).

**Deux vérifications attachées à ce choix** :

1. **Avant toute signature, sur l'hôte** : deux empreintes de `construire-image` sont admises et une troisième, non inscrite, est refusée ; la règle Kata et la coupure réseau visent aussi la variante. En cas d'échec, (a) demande elle aussi de toucher à la porte, et le choix est reposé. Prédictions : [`choix2-porte-predictions.md`](resultats/choix2-porte-predictions.md).
   **Tenue le 29/12 au niveau des règles** ([journal](resultats/choix2-porte.log), 17 contrôles conformes, 0 écart) : sur la provenance réelle de `sample-app` renommée en caddy, deux variantes inscrites sont admises, une troisième `construire-image` est refusée, et une variante sans Kata est refusée. Le label du TaskRun réel est celui que vise la coupure réseau, et ce TaskRun emploie déjà une seconde empreinte réelle de `construire-image` (`4dcbc4b7`, 07c). **Reste à mesurer** : la coupure elle-même et la vraie porte (signatures, scan, horodatage, VSA), aux étapes C et D.
   **Scripts** : cherché dans le dépôt le 29/12, les lectures directes de `taches.yml` par position (« la première référence ») ne visent que `publier-essai` ; `listee` compare l'empreinte exacte. Rien vu à changer pour `construire-image` et `preparer-entrees` ; les lectures par une variable ne sont pas toutes suivies.
2. **À l'étape D, dans la plateforme** : construire la source de caddy avec la recette de `sample-app` et relever le verdict de la porte. Si l'image est admise, c'est une réserve du bilan. Le test négatif du seuil (autre source) ne couvre pas ce cas.
   **Essayée sur l'hôte le 30/12, pas dans la plateforme** ([résultats et portée](resultats/choix2-recette-predictions.md)) : la recette de `sample-app` donne, à partir de la source de caddy, une image inutilisable, et les règles de la porte ne refusent rien sur une provenance artificielle. La porte garantit la source et des tâches revues, pas que la recette soit celle de l'application. Aucune des deux pipelines signées ne produirait ce mélange : l'essai dans la plateforme demanderait une pipeline signée de plus. **Tranché** : cette mesure est retenue comme réserve du bilan, l'essai dans la plateforme n'est pas fait (« 1 », verbatim, 2026-12-30T22:47:29Z, sur la question « Est-ce que l'essai fait sur l'hôte suffit pour passer au bilan (1), ou veux-tu l'essai dans la plateforme (2) ? »). À peser à la réouverture du choix 2 : seule l'option (b), avec sa règle, lierait les deux (*note du 31/12/2026* : inexact, voir la note plus haut).

- **(a) Inscrite dans une tâche signée par application (recommandé pour la première).** C'est le mécanisme en service. Il ne demande aucune règle de porte nouvelle **à condition de garder les noms** `construire-image`, `preparer-entrees` (pour la variante sans `web-dist`) et `prefetch-gomod`, que `porte.rego` et les politiques réseau citent en dur. Coût : une signature, une ligne de liste revue et une pose de la ConfigMap `porte` par application, par changement de recette et par montée de version de Go (précédent de la 07c).
- (b) Une tâche générique qui reçoit la recette par digest. Passe mieux à l'échelle, mais demande une règle de porte de plus pour comparer ce digest à la déclaration approuvée. L'artefact de packaging du deb a déjà ce trou : la porte ne le juge pas (dette écrite dans `porte.rego`).

**Limite commune, mesurée dans les règles le 29/12** (cas C1 et C2 du [journal](resultats/choix2-porte.log)), pas encore avec une vraie image : la [liste revue](../08-trust-plane/politique/porte/taches.yml) range les tâches par nom, pas par application, et `porte.rego` ne compare pas la recette à l'application jugée. Avec (a), une provenance de caddy construite par la tâche de `sample-app` ne reçoit aucun refus de ces règles ; ce lien tient seulement au gabarit du déclencheur, qui épingle la pipeline signée ; la porte ne le juge pas (aucune mention de `pipelineRef` dans ses règles propres). Dans l'autre sens, approuver la recette de caddy élargit aussi ce que la porte admet pour `sample-app`. L'erreur possible se limite à une autre recette **approuvée**. Avec (b) sans règle nouvelle, n'importe quelle recette passerait. Lier les deux dans la porte serait un changement de politique, à décider à part.

### 3. D'où viennent les dépendances

- **(a) Figées avec les sources, par écosystème (recommandé)** : ce que fait la plateforme.
- (b) Prises dans les paquets de la distribution, comme Debian pour caddy (39 paquets Go d'après l'étude). À rouvrir au premier deb ou rpm qui l'exige.

### 4. Ce que l'amont a déjà construit

Exemple de l'étude : Fedora empaquette l'archive de release de nextcloud sans rien construire.

- **(a) Refusé (recommandé)** : sinon la plateforme signe ce qu'elle n'a pas construit.
- (b) Accepté et marqué « non construit ici », puis bloqué par la porte de production. Demande une règle de plus.

### 5. La première application

**Tranché : caddy, en image** (« 1 », verbatim, 2026-12-29T16:35:48Z). Cet accord n'autorise ni téléchargement, ni signature, ni allumage des VM.

- **caddy, en image (recommandé)** : Go seul, `go 1.26.0` sans directive `toolchain`, 168 modules (`go.mod` lu le 10/12 à la tête du dépôt, pas à une version publiée). L'image de construction de la voie image est en Go 1.26.11 (07c). La recette est à écrire. C'est le seul fichier de l'amont lu avec succès : ni l'absence de npm, ni celle d'un Dockerfile amont ne sont vérifiées.
- Écartées pour commencer : traefik (yarn, Go 1.27) et prometheus (interface npm).

Inconnu : les failles que le scan trouvera. Cgo, reproductibilité et taille de la fermeture : mesurés à l'étape B.

## Format de la déclaration (étape A, écrit le 29/12)

Une application = un fichier `applications/<nom>.json`, sur le modèle de [`exemples/sample-app.json`](exemples/sample-app.json). **Une application est déclarée** depuis le 30/12 : [caddy](applications/caddy.json), copie exacte du [projet](exemples/caddy.json), approuvée par le propriétaire (« Oui », verbatim, 2026-12-30T12:54:11Z, sur la question « Je mets en vigueur la déclaration de caddy dans le dépôt ? »). L'exemple n'est lu par aucun script de service.

| Champ | Sens | Lu par |
|---|---|---|
| `spec.source` | Dépôt `workspace/` du Forgejo de la plateforme et commit complet ; ni branche ni tag, qui peuvent bouger | La porte, comme source attendue |
| `spec.closures` | Écosystèmes à figer et emplacement du manifeste ; `gomod` seul aujourd'hui, comme la porte | La pipeline de prefetch, à écrire |
| `spec.outputs` | Sorties : type (`image` seul), dépôt `builds/`, tâche de construction et son empreinte | La pipeline de construction, à écrire |

[`applications.py`](applications.py) contrôle les déclarations et rend la source attendue au format que `ec` reçoit. Il **refuse** : un fichier non commité ou différent de sa version commitée, tout champ inconnu, absent ou en double, une source hors de `workspace/`, une tâche de construction d'un autre nom que `construire-image`, une empreinte absente de la liste revue, et une sortie ailleurs que dans `builds/<nom de l'application>`. [Tests](applications_test.py) : 14 sur 14, sans réseau.

- **JSON et non YAML** : la bibliothèque standard de Python le lit, sans outil de plus, et un champ en double y est détecté. Kubernetes accepte aussi le JSON.
- **Limite** : un commit local suffit à « approuver ». Rien dans le script ne prouve l'accord du propriétaire.
- **Lien recette et application** : la déclaration nomme l'empreinte de la recette. Un script pourra donc la comparer à la provenance avant de saisir la porte. Ce contrôle, hors de la porte, réduirait la confusion mesurée en C1 et C2 ; il n'est pas écrit.
- **Pas encore branché** : ni la porte, ni les déclencheurs, ni le rejeu ne lisent ce fichier.

## Étape B : caddy sur l'hôte (faite le 29/12)

Accord du propriétaire : « 1 », verbatim, 2026-12-29T16:43:49Z, sur le téléchargement des sources et des modules depuis quatre hôtes nommés.

- **Tiré** ([journal](resultats/caddy-tirer.log), 7 OK, 0 KO) : caddy **v2.11.9**, commit `0d98caea`, `go 1.26.0` sans directive `toolchain`. Un seul paquet `main`, ni cgo, ni npm. Fermeture de 167 archives de modules, 190 Mio. Tag et commit sont signés, **signatures non vérifiées**.
- **Reproductible au bit près sur l'hôte** ([journal du passage 3](resultats/caddy-construire-passage3.log), 17 OK, 0 KO) : deux constructions sans cache, avec des dates différentes, donnent la même image, `df740531`. Le binaire est le même hors de BuildKit, avec deux processeurs, aux mêmes chemins. Il démarre, rend `v2.11.9` et sert un fichier. Sans la fermeture, la construction échoue.
- **Défaut trouvé et corrigé : caddy sans version dans le SBOM.** Au [passage 1](resultats/caddy-construire.log), l'image `abd91cbc` était reproductible, mais Syft y voyait caddy en `UNKNOWN`. [Mesuré](resultats/caddy-grype.log) : 15 avis visant caddy v2.4.0 n'auraient pas été vus. La recette inscrit maintenant la version là où Syft la lit ([quatre réglages essayés](resultats/caddy-version-scan.log)), sans toucher au scanner. Prix : plus de `-trimpath`, donc des chemins de construction dans le binaire.
- **Portée : toute la plateforme.** `sample-app` est aussi `UNKNOWN` ([relevé](resultats/caddy-fusion-sbom.log)), sans effet puisqu'aucun avis ne vise ce projet d'essai. **Le choix de la recette est donc provisoire** : voir le choix 6.
- **Avis au 29/12** : 25 lignes, 0 KEV, avec une base Grype prise dans le cache d'une autre session, en lecture seule. Fichier du 23/12 à 23:02Z ; sa date de construction n'est pas lue. Avis sur caddy v2.11.9 lui-même : 0. Une partie vise la bibliothèque de Go 1.26.11, corrigée en 1.26.12. La porte ne bloque que les KEV.
- [Passage 2](resultats/caddy-construire-passage2.log) : 15 OK, 2 KO, défaut du banc (`/proc` absent), même image.
- **Sources de l'amont non modifiées** : [recette](recettes/caddy/Dockerfile) hors de son dépôt, version fixée par la variable qu'il prévoit.

**Réserves de l'étape B**

- **Signatures de l'amont non vérifiées** : le tag porte une signature SSH et le commit est signé. Les vérifier demande de télécharger une clé, d'un hôte à nommer. Les modules, eux, sont contrôlés par `go.sum`.
- **Hôtes réellement joints au tirage** : non mesurés. L'accord en nommait quatre.
- **Effacements** : au passage 1, le script effaçait par une variable, contre la règle du projet. Il refuse maintenant tout `PASSAGE` qui n'est pas un nombre et n'efface plus rien.

**À régler avant l'étape C**

- **Mémoire** : réglé au banc, les tailles actuelles suffisent (voir l'étape C). À confirmer en pod.
- **Version** : la recette la reçoit en paramètre, sinon il faudrait signer une tâche par version de caddy. La tâche `construire-image` actuelle n'a aucun paramètre. **Rien ne lie encore ce paramètre au commit** : une version fausse masquerait les avis. `preparer-entrees`, qui a le dépôt, devra vérifier que le tag de cette version désigne le commit déclaré ; `construire-image` n'a ni git ni réseau.
- **Correctif lié à Syft 1.38.0** : caddy n'a pas de variable `main.version`. Go inscrit quand même l'option et Syft la lit. Le contrôle B-11 est à refaire dans le pod d'essai et à chaque changement de Syft.
- **Autre BuildKit** : 0.25.2 ici, v0.34.1 dans la plateforme. Le digest `df740531` est une prédiction pour C, pas un acquis.
- **Rejeu indépendant** : `rebuild.sh` et `verifier_entrees.py` (brique 10) nomment `sample-app`, son `web-dist` et ses options de compilation en dur. Ils ne savent pas rejouer caddy ; adaptation à prévoir pour l'étape D.
- **Autres binaires Go** : Syft donne `UNKNOWN` à tout module principal construit sans version inscrite. À contrôler pour chaque application.
- **Limites de l'image** : ni certificats racines, ni dossier inscriptible, ni notices de licence. Suffisant pour le seuil, pas pour un vrai service ni pour une diffusion.

## Choix 6 : où rendre la version de l'application visible au scan (tranché : (a), provisoire)

**Décision du propriétaire** : « 1 », verbatim, 2026-12-29T20:53:24Z. À rouvrir à la deuxième application, avec le choix 2.

Le scan ne voit pas la version d'une application Go que la plateforme compile elle-même. Trois voies mesurées.

| | (a) Dans chaque recette | (b) Dans le scanner | (c) Par Go, depuis le tag git |
|---|---|---|---|
| Mécanisme | La recette inscrit la version reçue en paramètre | Syft cherche une forme de version dans le contenu du binaire | Go lit le tag du commit construit |
| Mesuré | caddy : v2.11.9 | caddy : v2.11.9 ; `sample-app` : v1.0.0 ; `runc` : `v1.3.3-0-gd842d771`, forme différente, effet sur Grype non mesuré ; `rootlesskit` : rien trouvé ([relevé](resultats/version-contenu.log)) | caddy : v2.11.9, `-trimpath` gardé ([relevé](resultats/version-vcs.log)) |
| Ce qui change | La recette de caddy, pas encore signée | Le script du scanner dans le cluster, donc le SBOM de toutes les images | L'image de build, qui n'a pas git, et les entrées, qui n'ont pas le dépôt git |
| Faiblesse | La version peut être fausse si rien ne la compare au tag ; un oubli ne se voit pas | Une recherche par forme peut manquer la version ou en prendre une autre ; quatre binaires essayés | La plus chère : image de build à refaire et à signer |
| `sample-app` | Reste `UNKNOWN`, sauf à re-signer sa tâche | Corrigé | Reste `UNKNOWN`, sauf à refaire son image |

**Recommandation : (a), provisoire**, à rouvrir à la deuxième application comme le choix 2 : rien de ce qui est en service ne change. Elle suppose un contrôle dans `preparer-entrees`, qui a le dépôt : le tag de la version doit désigner le commit déclaré. **(c) est la meilleure cible à terme** : la version vient du commit lui-même.

**Garde-fou à écrire** : refuser une application déclarée dont la version manque au SBOM. Appliqué à toutes les images, il refuserait aussi `sample-app`.

## Étape B2 : caddy dans Forgejo (faite le 29/12)

Accord du propriétaire : « 1 », verbatim, 2026-12-29T17:12:50Z. [Script](caddy-forgejo.sh), [prédictions](resultats/caddy-forgejo-predictions.md), sur le modèle de `traefik` dans la brique 01.

- **Copié** ([miroir](resultats/caddy-forgejo-miroir.log), [fork](resultats/caddy-forgejo-fork.log)) : `mirror/caddy`, 47 branches et 159 tags, en 35,1 s et 49 Mo dans la VM ; puis `workspace/caddy`, son fork. La déclaration exige un dépôt `workspace/`.
- **Mêmes sources que sur l'hôte** ([contrôle, passage 2](resultats/caddy-forgejo-controler-passage2.log), 18 OK, 0 KO) : tag v2.11.9, commit `0d98caea` et arbre `5af03295`, relus dans les objets git par une lecture anonyme.
- **Droits** : seul `poc-sync` écrit, parmi les trois comptes de synchro et d'essai. Aucun webhook, aucune synchro planifiée. Droits lus dans Forgejo, pas essayés par un push.
- **Consultable dans Grafana** : 11 lignes de journal de la synchro. La trace des créations dans Forgejo (dépôts, fork, droit) n'y a pas été cherchée.
- **Écart** : une autre session avait allumé les VM à la même heure pour sa propre opération, et c'est elle qui les éteint. La sortie vers `github.com` avec `sc-stockage` seule n'est donc pas mesurée.
- **Contrôle corrigé** ([passage 1](resultats/caddy-forgejo-controler.log), 1 KO) : l'API de Forgejo 15.0.11 rend l'identifiant du commit à la place de celui de l'arbre.
- **Au rejeu de zéro** : rien ne recrée ces dépôts. Le script est à rejouer, ou à ajouter au rejeu, si caddy y entre.

## Étape C : tâches et pipelines (faite le 29/12 : caddy construit et signé par la plateforme)

Les modèles sont des copies de ceux de `sample-app`, sous les mêmes noms, donc avec les mêmes règles de réseau, de Kata et de porte. [Prédictions](resultats/caddy-taches-predictions.md), [script](caddy-taches.sh).

| Modèle | Ce qui change |
|---|---|
| [`preparer-entrees`](taches/preparer-entrees.yaml) | Plus de `web/dist` ; **la version donnée doit être un tag posé sur le commit construit**. Rien n'y nomme caddy |
| [`construire-image`](taches/construire-image.yaml) | Recette de caddy ; version passée à la recette ; dossier de travail de BuildKit ramené à ses 4 Gio (voir plus bas) |
| [`prefetch-caddy`](pipelines/prefetch-caddy.yaml) | Nom et dépôt de sortie ; ses deux tâches sont déjà signées |
| [`caddy`](pipelines/caddy.yaml) | Version fixée par la pipeline signée. Le créateur du run ne fournit que le dépôt et le commit |

Lu dans le dépôt, sans le cluster : l'image de prefetch a Go 1.26.10 pour un caddy qui demande 1.26.0 ; les règles de Zot, de signature et d'admission acceptent les nouveaux noms. L'étiquette des bundles sera `21`, encore inutilisée dans le dépôt.

Joué sur l'hôte, sans réseau, avec les vrais scripts des tâches :

- **Version contrôlée** ([journal](resultats/caddy-taches-sources-passage2.log), 9 OK, 0 KO) : v2.11.9 acceptée sur son commit ; refusées : la version d'un autre commit, une version sans tag, une option glissée derrière la version, deux lignes, une valeur vide. Même résultat avec les outils de busybox ([journal](resultats/caddy-taches-sources-passage4.log)), les seuls de l'image de BuildKit ; `git` reste celui de l'hôte.
- **Construction dans les tailles actuelles** ([journal](resultats/caddy-taches-memoire-4096-5800-passage4.log)) : image `df740531`, encore identique. Pic de mémoire 4332 Mo sur 5800, tmpfs 3458 Mo sur 4096, aucun arrêt faute de mémoire. J'avais prédit un échec : prédiction fausse.
- **Limites** : BuildKit 0.25.2 sans root au lieu de v0.34.1 en root ; ni Kata ni virtio-fs ; l'étape `entrees`, qui tire de Zot, n'est pas jouée. Seize processeurs visibles au lieu de trois : le banc compile sans doute plus de paquets à la fois, donc son pic de mémoire est probablement un majorant, pas une mesure de l'invité.
- **Passages écartés** : le deuxième banc de mémoire laissait la compilation hors du plafond ; le premier et le troisième avaient un défaut d'outillage. Journaux gardés, sauf celui d'un passage de contrôle (numéro 99), resté hors du dépôt.
- **Pour l'étape D** : la recette n'a pas `-trimpath`, donc le second moteur du rejeu (brique 10), qui compile à un autre chemin, ne rendra plus le même binaire. Réglable dans l'outil du rejeu, sans changer la recette (voir la fin de l'étape C). Avant le scan, écrire aussi le contrôle qui refuse une application déclarée sans version dans son SBOM.

Suite, en deux accords séparés, car l'essai peut encore changer une tâche avant sa signature :

1. **Prefetch et pods d'essai** : fait, ci-dessous.
2. **Signature des deux tâches et de la pipeline `caddy`, construction** : fait, ci-dessous. L'inscription dans la liste revue de la porte vient ensuite, avec l'étape D : c'est un choix à part.

### Premier envoi : prefetch et pods d'essai (fait le 29/12)

Accord « Oui » du 2026-12-29T21:42:09Z. [Prédictions](resultats/c1-predictions.md), [script](caddy-plateforme.sh). Les trois VM ont été allumées puis éteintes.

- **Dépendances téléchargées par la plateforme** ([journal](resultats/caddy-plateforme-prefetch.log)) : fermeture `175d4bc4`, 1192 fichiers, tous identiques à ceux de l'hôte. Provenance signée par Chains et horodatée.
- **Version** : `preparer-entrees` accepte v2.11.9 sur son commit. Les refus n'ont été joués que sur l'hôte.
- **Construction sous Kata, avec BuildKit v0.34.1** ([journal](resultats/caddy-plateforme-essai-passage3.log)) : **image `df740531`, identique à celle de l'hôte**, même binaire, caddy v2.11.9 dans le SBOM. 140 s, 1833 Mo de mémoire encore libres au plus bas, aucun arrêt faute de mémoire.
- **Réseau** : le pod de construction ne joint pas Zot ; la même sonde le joint depuis `preparer-entrees`.
- **Grafana** : journaux des pods, événements et audit de Zot lus ([journal](resultats/caddy-plateforme-grafana.log)).

**Un défaut trouvé avant la signature** ([passage 2](resultats/caddy-plateforme-essai-passage2.log)) : la construction manquait de place. Kata ignore la taille déclarée du dossier en mémoire et donne la moitié de la mémoire de l'invité, soit 2988 Mo au lieu de 4096. caddy en demande environ 3460 ; `sample-app`, 1123, ne le montrait pas. La tâche rend maintenant au dossier sa taille et la relit, sans mémoire de plus. Banc de l'hôte rejoué avec elle, en partant de 3000 Mo : même image ([journal](resultats/caddy-taches-memoire-3000-5800-passage6.log)) ; les mesures de mémoire plus haut datent d'avant cette correction. Le premier passage s'était arrêté avant toute création : il manquait des limites au pod.

**À savoir pour la suite**

- **Publication lente** : 378 s pour 1192 fichiers, un par couche. Une application dix fois plus grosse approcherait ou dépasserait le délai d'une heure, si la durée suit le nombre de fichiers (non mesuré).
- **Marge de 640 Mo environ** sur le dossier de BuildKit : une application plus grosse que caddy demandera d'autres tailles.
- **Place de `sc-build`** : environ 5,7 Gio libres, proche du seuil où le nœud purge ses images.
- **Laissés** : le PipelineRun `c1-prefetch-caddy-1` et son volume, la fermeture et la pipeline dans Zot.

**Écarts**

- La question posée au propriétaire nommait le descellement d'OpenBao, pas ce qui va avec : pods de la TSA et de Chains supprimés puis recréés, témoin de la TSA, un passage d'horodatage.
- Hors script : agrandissement du dossier de BuildKit dans le pod du passage 2, par `kubectl exec`, pour essayer le remède ; quelques lectures par kubectl et Grafana.
- Le script a été relu avant son lancement. Les limites du pod, le besoin de place de l'essai et la correction de la tâche ont tourné avant d'être relus.

**Réserve pour les autres tâches sous Kata** (`construire-image`, `construire-deb`, `construire-rpm`, `construire-builder`, `construire-racine-rpm`) : elles déclarent aussi 4 Gio pour 6 Gio de mémoire, donc n'en ont sans doute que la moitié. Elles ont réussi avec ; non mesuré pour chacune.

### Second envoi : signature et construction (fait le 29/12)

Accord « Oui » du 2026-12-29T22:29:32Z. [Prédictions](resultats/c2-predictions.md). VM allumées puis éteintes à 22:48:59 UTC.

| N° | Résultat |
|---|---|
| C2-1 | Tenu : les fichiers signés sont ceux essayés en pod ([journal](resultats/caddy-plateforme-signer-caddy.log)) |
| C2-2 | Tenu : tâches et pipeline publiées sous `21`, digests prédits, autres étiquettes inchangées ([journal](resultats/caddy-plateforme-publier-caddy.log)) |
| C2-3 | Tenu : `c2-caddy-1` réussi, construction sous Kata en 190 s ([journal](resultats/caddy-plateforme-construire.log)) |
| C2-4 | Tenu : **image publiée `builds/caddy@df740531`**, celle de l'hôte et du pod d'essai |
| C2-5 | Tenu : deux provenances signées par Chains et horodatées ; commit, fermeture, image de build, pipeline et trois tâches y sont par digest |
| C2-6 | Tenu au niveau des règles, ci-dessous |

Journaux des trois pods, événements et audit de Zot lus dans Grafana ([journal](resultats/caddy-plateforme-grafana-caddy.log)).

**Les règles de la porte sur la vraie provenance** ([prédictions](resultats/c3-porte-predictions.md), [journal](resultats/caddy-porte.log), 11 OK, 0 KO), sur l'hôte et sans réseau :

- avec la liste revue actuelle, caddy est refusé, pour ses deux tâches non inscrites et rien d'autre ;
- avec les deux inscrites, aucun refus ; `sample-app` reste admis ;
- une autre source, un autre commit ou une construction sans Kata restent refusés.

Ce ne sont que les règles : ni `ec validate image`, ni signatures, ni scan, ni rejeu.

**Réseau de ce run** : la coupure n'a pas été sondée. Lu dans la provenance signée : la construction porte l'étiquette `construire-image`, celle que vise la règle `construction-sans-sortie`, et Kata. La sonde n'a tourné que dans le pod d'essai.

**Pour le rejeu** : les tâches signées peuvent rester telles quelles ; ce sont les outils de la brique 10 qui changent.

- L'outil de vérification sait lire la recette dans la tâche signée de caddy : même empreinte que celle qu'elle contrôle. La version `v2.11.9` est dans la provenance signée.
- Le second moteur devra compiler aux chemins de la recette. C'est déjà mesuré à l'étape B : un `go build` hors de BuildKit, aux mêmes chemins, donne le même binaire `dbc6eaec` ([journal](resultats/caddy-construire-passage3.log), B-9). Il ne compte pas dans le verdict.
- À changer : `sample-app` et `web-dist` inscrits en dur, la version à passer à BuildKit, le dépôt de la VSA. Place et mémoire de la VM de rejeu pour caddy : non mesurées.

**Écarts**

- La question ne nommait toujours pas le témoin de la TSA ni l'attente d'un passage d'horodatage.
- Le banc des règles de la porte n'était pas annoncé ; il n'a pas été relu avant son passage.
- Le script a été relu avant son lancement, sauf le témoin sans clé et l'effacement de l'identifiant de Zot, ajoutés à la suite de cette relecture.

**Laissés** : `builds/caddy`, les deux tâches et la pipeline sous `21` dans Zot ; le PipelineRun `c2-caddy-1` et son volume. S'y ajoutent depuis le 30/12 le PipelineRun `c2-caddy-2` et son volume, deux attestations de plus sur l'image, puis l'attestation de rejeu, celle du scan et la ConfigMap `scan-config-caddy-1`. Les Jobs de la porte s'effacent une heure après leur fin.

## Étape D : rejeu préparé sur l'hôte (2026-12-29T23:15:50Z)

Rien n'a tourné dans une VM, rien n'est signé, Zot n'est pas lu. [Dessin et prédictions](resultats/d1-rejeu-dessin.md), écrits avant le code.

| N° | Résultat | Preuve |
|---|---|---|
| D1-1 | Outils générés depuis ceux des briques 10 et 16 ; toutes les règles servent, aucun nom de `sample-app` ne reste | [différences](resultats/rejeu-caddy-copie.diff) |
| D1-2 | Version `v2.11.9` lue dans la provenance signée de l'étape C ; six entrées modifiées refusées, chacune pour le bon motif | [passage 3](resultats/caddy-rejeu-banc-entrees-passage3.log) |
| D1-3 | Image reconstruite avec le Go officiel et une image de build différente de celle de la plateforme : **même image `df740531`** | [journal](resultats/caddy-rejeu-banc-rebuild.log) |
| D1-4 | Second moteur (`go build` direct) : même binaire `dbc6eaec` | même journal |
| D1-5 | Témoin négatif, une lettre changée dans une source : autre image, verdict FAILED | [journal](resultats/caddy-rejeu-banc-negatif.log) |
| D1-6 | Mémoire : pic de 5 031 Mo sous un plafond de 5 600, aucun arrêt ; racine de BuildKit de 3 433 Mo (6 000 prévus) ; 5 600 Mo de mémoire au témoin négatif, cache de fichiers compris. Place : **7 301 Mo écrits au plus haut** | mêmes journaux |
| D1-7 | Aucun fichier de la brique 10 modifié | git |

**Place dans la VM de rejeu** : à relire avant le rejeu. Au dernier relevé (28/12), elle avait 9 497 Mo libres. La marge serait d'environ 2 Go, moins ce que le rejeu du deb noble a laissé.

**Ce que le banc ne prouve pas** : cosign y est simulé, donc ni la signature de Chains ni l'horodatage ne sont vérifiés. BuildKit y tourne sans root, avec le busybox de l'hôte. Le script de l'hôte, [`rejeu-caddy.sh`](rejeu-caddy.sh), n'a jamais été lancé ; seules ses lectures du journal et de la provenance, et une de ses gardes, ont été essayées. Au cas nominal, l'outil de vérification clone le dépôt de l'étape B, et non un bundle git tiré de Forgejo : ce dernier reste à essayer. Le Go est de la même version que celui de la plateforme ; c'est l'image de build qui diffère.

**Version au SBOM (choix 6)** : un [correctif](correctifs/scanner-version.patch) du script de scan refuse une application dont la version attendue manque au SBOM. Sans version attendue, rien ne change ([banc](resultats/caddy-scan-banc.log), 6 sur 6). **Non appliqué, et incomplet** : il modifie un script en service dans le cluster, et ce qui est écrit pour caddy n'est qu'un [rendu du job](resultats/caddy-scan-rendre.log), jamais lancé. La version attendue y vient de la provenance signée ; seul le conteneur qui analyse la reçoit. Reste à trancher avant de le lancer : un scan unique, valable 7 jours pour la porte, ou un scan planifié chaque jour comme pour les autres artefacts. Le correctif touche aussi le script de tous les scans planifiés : à poser hors de leurs horaires.

**À décider par le propriétaire**

1. **Fait** : la [politique de rejeu](rejeu-caddy/politique-replay-caddy.md), validée (« Oui », verbatim, 2026-12-30T11:29:44Z), niveau SLSA 3 par comparaison compris. Le délai de 24 h est **gardé** (« 1 », verbatim, 2026-12-29T23:29:28Z, sur la question « Garde-t-on le délai de 24 h avant le rejeu compté de caddy ? ») : rejeu possible après le 2026-12-30T22:45:02Z. **Puis levé** par le propriétaire le 30/12 (« Ne tiens pas compte du délai de 24h », verbatim, 2026-12-30T21:46:19Z, puis « 2 », 2026-12-30T21:46:57Z, « Lever le délai et pousser ») ; politique, `vsa.py` et `rejeu-caddy.sh` modifiés avant toute signature. Elle sera figée par la poussée du commit qui la porte.
2. **Fait dans le dépôt, puis dans le cluster** : l'inscription des deux tâches de caddy dans la liste revue (« Oui », verbatim, 2026-12-30T12:34:56Z, sur la question « J'inscris les deux tâches de caddy dans la liste revue du dépôt ? » ; [application](resultats/caddy-liste-inscrire-appliquer.log), 7 sur 7 ; [contrôle après enregistrement](resultats/caddy-liste-inscrire-apres.log), 3 sur 3). **Posée le 2026-12-30T16:44:02Z** (« Oui », verbatim, 2026-12-30T16:17:07Z ; [prédictions et résultats](resultats/d7-pose-predictions.md), [journal](resultats/caddy-pose-pose.log), 0 écart) : la vraie porte ne trouve plus de violation des règles de provenance pour caddy, et le refuse encore faute de scan et de VSA ; le deb en service est jugé comme avant. La pose a emporté aussi `construire-image@d55772f7` (Go 1.26.12, inscrite le 30/12 par la session « closure »). Répétée à sec le 2026-12-30T11:31:26Z ([prédictions](resultats/d4-liste-predictions.md), [journal](resultats/caddy-liste-banc.log), 18 sur 18) : deux références ajoutées, aucune retirée ; avec elles, les règles de la porte admettent caddy et `sample-app`, refusent caddy présenté pour un autre dépôt, un autre commit ou sans Kata, et sa déclaration est admise. L'état final, déclaration comprise, tient dans une copie jetable du dépôt ([journal](resultats/caddy-liste-copie.log), 7 sur 7). Les scripts qui lisent la liste ont été relus : aucun ne prendrait une tâche pour une autre ; ceux qui comparent le cluster au dépôt échouaient jusqu'à la pose. **Portée** : la porte acceptera ces deux tâches dans toute provenance, pas seulement pour caddy ; la source attendue, prise dans la déclaration, lie l'image à son application.
3. Le correctif du scan.

**Suite** : une séance dans la VM de rejeu, sans rien signer, faite le 30/12 (section suivante).

**La déclaration de caddy manquait.** Le seuil demande une construction « depuis une déclaration approuvée ». Or la plateforme a construit caddy depuis les paramètres du PipelineRun : aucune déclaration n'était écrite. Elle est [en vigueur](applications/caddy.json) depuis le 30/12 (2026-12-30T12:54:58Z), avec le commit et la tâche réellement employés : la provenance signée du 29/12 porte la même source et la même tâche ([journal](resultats/caddy-declaration-apres.log), 7 sur 7 ; [prédictions](resultats/d5-declaration-predictions.md)). Elle reste postérieure à la construction, dont le script avait le commit écrit en dur. **Décidé** : caddy sera reconstruit depuis sa déclaration (« Oui », verbatim, 2026-12-30T13:28:55Z, sur la question « Faut-il reconstruire caddy depuis sa déclaration ? »). Le lanceur lit maintenant la déclaration et refuse sans elle ([banc](resultats/caddy-lanceur-banc-passage4.log), 14 sur 14 ; [prédictions et déroulé](resultats/d6-reconstruction-predictions.md)). **Fait** (« Oui », verbatim, 2026-12-30T16:12:39Z) : `c2-caddy-2`, créé le 2026-12-30T16:39:47Z depuis la déclaration, redonne la même image `df740531` ([journal](resultats/caddy-plateforme-construire-passage2.log)). Réserve : c'est le script de lancement qui lit la déclaration ; la provenance ne la cite pas, et la plateforme n'empêche pas de lancer la pipeline autrement. D'après le code, une reconstruction qui redonne la même image ne relancerait pas les 24 h ([lecture](resultats/d5-declaration-predictions.md)).

**Porte réelle et test négatif, écrits, pas encore lancés à ce stade** (ils l'ont été le 30/12, voir plus bas) : [`caddy-porte-reelle.sh`](caddy-porte-reelle.sh). La source attendue et la tâche viennent de la déclaration approuvée ; sans elle, le script s'arrête. Le test négatif juge la même image pour un autre dépôt, puis pour un autre commit. Il attend un refus pour ce seul motif.

**Niveau SLSA 3** : comparé, pas mesuré à nouveau. Hors script, la tâche de construction de caddy ne diffère de celle de `sample-app`, mesurée dans la brique 08, que par le paramètre `version`.

**Défauts du banc, corrigés** : au premier passage, un outil introuvable faisait tout échouer, et les refus passaient pour bons ; le banc exige depuis le bon motif. Au deuxième, le clone de l'étape B, limité à un commit, ne pouvait pas servir de dépôt transporté. Les journaux sont gardés.

**Écarts**

- Le banc du scan a été lancé avant son commit, sans prédiction écrite. Celui du rejeu a été modifié puis relancé avant commit pour les passages 2 et 3 des entrées et pour le témoin négatif.
- Dix-sept lignes sur les interfaces réseau de l'hôte ont été retirées du journal `rebuild` après coup, avant son commit ; une ligne le signale à leur place.
- Relu par le conseiller après les passages. Les corrections qui ont suivi, la porte réelle et la déclaration en projet ne sont pas relues.

## Étape D : répétition dans la VM de rejeu (2026-12-30T09:17:49Z)

Faite sur « 1 » (verbatim, 2026-12-30T09:13:03Z), réponse à « Je lance cette séance, suppression des quatre dossiers comprise ? ». [Déroulé et prédictions](resultats/d2-seance-a-predictions.md), écrits la veille : **DA-1 à DA-7 tenues**. Cette répétition **ne compte pas** comme rejeu : le lien réseau était établi, et les 24 h n'étaient pas écoulées.

| N° | Résultat | Preuve |
|---|---|---|
| DA-1 | Go 1.26.11, BuildKit 0.25.2, outils et clé présents ; place insuffisante avant nettoyage (7 769 Mo pour 8 600 exigés) | [relevé](resultats/caddy-rv-releve.log) |
| DA-2 | Dossiers de travail des rejeux Ubuntu 24.04 et Debian 12 supprimés dans la VM : 11 203 Mo libres | [journal](resultats/caddy-rv-nettoyer.log) |
| DA-3 | Image, entrées et sources copiées depuis Zot et Forgejo, en anonyme ; deux bundles horodatés | [journal](resultats/caddy-rv-transporter.log) |
| DA-4 | **Vraies signatures et horodatage de caddy vérifiés dans la VM**, sources tirées de Forgejo, version `v2.11.9` lue dans la provenance : 0 KO | [journal](resultats/caddy-rv-verifier.log) |
| DA-5 | **Même image `df740531`**, même binaire `dbc6eaec` par les deux moteurs, en 2 min 26 s ; pic de mémoire de 5,1 Go, aucun arrêt faute de mémoire | [journal](resultats/caddy-rv-repetition.log), [relevé de fin](resultats/caddy-rv-fin-seance-a.log) |
| DA-6 | Décision refusée pour les trois motifs attendus (lien au départ, lien à la fin, délai de 24 h) ; aucun énoncé écrit | [journal](resultats/caddy-rv-vsa_essai.log) |
| DA-7 | Les deux VM éteintes sans arrêt forcé ; cluster resté éteint | [journal](resultats/caddy-rv-arreter-a.log) |

**Place pour le rejeu compté** : 4 791 Mo libres à la fin. Le script efface d'abord la répétition, qui occupe environ 6,1 Go : il devrait en rester près de 10,9 Go. Depuis, le script relit la place après l'effacement et s'arrête sous 8 600 Mo, avant de couper le lien (jamais lancé sous cette forme). [Déroulé et prédictions du rejeu compté](resultats/d3-seance-b-predictions.md).

**Resté non essayé ce jour-là, à 09:20 UTC** : la coupure du lien pour caddy, la signature et la publication de la VSA, le scan, la porte réelle.

**À dire**

- L'image de build refaite dans la VM (`0fd3ae1a`) n'est pas celle du banc sur l'hôte (`f802eedf`). Elle n'entre pas dans le verdict, et l'image de caddy est la même avec trois images de build différentes. Cause non cherchée ; le busybox de l'hôte, employé au banc, en est une possible.
- Une autre session a poussé une image dans Zot pendant la séance (étiquette neuve `go1.26.12` du dépôt `plateforme/builder-go-voie-d`), sur un accord qu'elle déclare tenir du propriétaire. Son heure annoncée recoupe le transport. Sans effet ici : tout est copié par digest, puis revérifié.
- **Écart** : le relevé de fin a été fait par une commande directe, non enregistrée avant d'être lancée et absente du déroulé écrit : lecture seule, avec sudo pour le journal du noyau et la taille des dossiers.
- Relu par le conseiller après l'enregistrement (`5a4c2ef2`). Les corrections qui ont suivi, dont le contrôle de place et le déroulé du rejeu compté, ne sont pas relues.

## Étape D : rejeu compté et attestation signée (2026-12-30T22:00:39Z)

Faits sur « Oui » (verbatim, 2026-12-30T19:53:20Z), puis avancés d'environ 55 minutes : le propriétaire a levé le délai de 24 h (« Ne tiens pas compte du délai de 24h », puis « 2 »). [Prédictions](resultats/d3-seance-b-predictions.md) : **DB-1 à DB-5 tenues**.

- **Même image au bit près**, `df740531`, reconstruite en 77 s dans la VM de rejeu, réseau coupé ([journal](resultats/caddy-rv-rebuild.log)). La VM n'a rien émis pendant la coupure. Le second moteur donne le même binaire que l'image.
- **Attestation signée** dans la VM avec la clé du domaine de rejeu ([journal](resultats/caddy-rv-vsa.log), [énoncé](resultats/caddy-rv-vsa-enonce.json), [bundle](resultats/caddy-rv-vsa.bundle.json)). Revérifiée sur l'hôte le même soir, sans journal : acceptée avec la clé du domaine, refusée pour un autre digest et avec la clé de Chains.
- **VM éteinte** à 2026-12-30T22:00:50Z ([journal](resultats/caddy-rv-arreter-b.log)).

**Réserves**

- **Écart de 23 h 07 min** entre la fin de la construction et le rejeu, au lieu de 24 h : dérogation du propriétaire, inscrite dans la [politique](rejeu-caddy/politique-replay-caddy.md) que cite l'attestation. Le point 1 du seuil est donc tenu, pour le rejeu, sous dérogation.
- L'attestation cite `c2-caddy-1`, construite **avant** la déclaration. `c2-caddy-2`, construite depuis la déclaration, a donné la même image.
- Elle n'est pas horodatée, comme celles de la brique 10. Publiée ensuite, voir la section suivante.

## Étape D : caddy admis par la vraie porte, et refusé pour une autre source (2026-12-30T22:29:15Z)

Séance dans le cluster sur « Oui » (verbatim, 2026-12-30T22:14:22Z), publications, signature du scan et reprises comprises. [Prédictions et résultats](resultats/d8-cluster-predictions.md) : **W-1 à W-10 tenues**, le scan au troisième passage.

- **Admis** ([journal](resultats/caddy-rv-porte-porte.log)) : aucune violation, horodatage complet, attestation de rejeu retenue, scan bon.
- **Refusé** pour un autre dépôt, puis pour un autre commit, avec ce seul motif ([journal](resultats/caddy-rv-porte-refus.log), qui finit en code 1 à cause d'un attendu faux de mon script, sans rapport avec le refus). C'est la source attendue qui change : aucune image n'a été construite depuis une autre source.
- **Scanné** ([journal](resultats/caddy-scan-cluster-lancer.log), [bundle](resultats/caddy-scan.bundle.json)) : 26 entrées pour 19 avis distincts, aucun connu comme exploité. Le job avait sa propre ConfigMap, avec le correctif de version : les scans planifiés n'ont pas changé. Cela remplace l'idée, écrite plus haut, de modifier le script partagé.

**Réserves**

- **Scan unique** : la porte le refusera après le 2027-01-06T22:28:17Z (7 jours). Aucun scan planifié, aucune alerte et aucun KPI ne suivent caddy.
- **L'état du Job de la porte ne dit pas tout** : il reste « réussi » quand `ec` refuse, par choix de la 08. Il faut lire son verdict ([détail](resultats/d8-cluster-predictions.md)).
- **La déclaration n'est pas imposée par la plateforme** : la provenance ne la cite pas ; c'est le script qui donne à la porte la source déclarée.
- Six avis de gravité haute, dont trois sur la bibliothèque standard de Go 1.26.11, celle de l'image de build.

**Suite** : le bilan ci-dessous.

## Clôture et bilan (bilan écrit le 2026-12-30T22:48:11Z, clôture inscrite le 2026-12-30T23:16:35Z)

**Brique 21 CLOSE, seuil atteint avec réserves** (« 1 » = « Clore avec réserves », verbatim, 2026-12-30T23:16:16Z, sur la question « Veux-tu clore la brique 21 avec ces réserves (1), ou la laisser ouverte (2) ? »). La clôture ne vaut ni poussée, ni acceptation de l'ADR 0007. Ce bilan relit les journaux, sans mesure nouvelle.

### Le seuil, fait par fait

| Seuil | Fait | Preuve | À savoir |
|---|---|---|---|
| 1. Construite par la plateforme depuis une déclaration approuvée | Oui, `c2-caddy-2` | [journal](resultats/caddy-plateforme-construire-passage2.log), [déclaration](applications/caddy.json) | La plateforme n'impose pas la déclaration : le script de lancement la lit |
| 1. Admise par la porte avec tous ses contrôles | Oui, aucune violation ; horodatage, attestation de rejeu et scan bons | [journal](resultats/caddy-rv-porte-porte.log) | Scan unique, valable jusqu'au 2027-01-06T22:28:17Z |
| 1. Rejouée au bit près dans le domaine de replay | Oui, `df740531`, réseau coupé | [rejeu](resultats/caddy-rv-rebuild.log), [attestation](resultats/caddy-rv-vsa.log) | **23 h 07 min après la construction au lieu de 24 h**, sur décision du propriétaire. L'attestation cite `c2-caddy-1`, construite avant la déclaration ; même image |
| 2. Image d'une autre source refusée | Oui, pour un autre dépôt et un autre commit, avec ce seul motif | [journal](resultats/caddy-rv-porte-refus.log) | **Pas à la lettre** : c'est la source attendue qui a changé, aucune image n'a été construite depuis une autre source. Le journal finit en « 2 écart(s) », code 1 : mon script attendait à tort un Job en échec. Corrigé, jamais rejoué ; les deux verdicts de refus, eux, sont dans le journal |

**Avis de la session** : seuil **atteint avec réserves**. Deux points ne sont pas tenus à la lettre : le délai de 24 h, levé par le propriétaire, et le test négatif, fait en changeant la source attendue. Le propriétaire a clos avec ces points comme réserves.

### Réserves

1. **La recette n'est pas liée à l'application.** Les règles de la porte admettent toute tâche inscrite. Essayé sur l'hôte, sur une provenance artificielle, pas dans la plateforme : le propriétaire a retenu cette mesure (« 1 », verbatim, 2026-12-30T22:47:29Z, sur la question « Est-ce que l'essai fait sur l'hôte suffit pour passer au bilan (1), ou veux-tu l'essai dans la plateforme (2) ? »). [Détail](resultats/choix2-recette-predictions.md).
2. **La déclaration n'est pas imposée.** La provenance ne la cite pas, et c'est un script qui donne à la porte la source attendue. Lancer la pipeline autrement reste possible.
3. **Rejeu sous dérogation**, et attestation sur la construction antérieure à la déclaration (tableau).
4. **Test négatif sur la source attendue**, journal en code 1 (tableau).
5. **caddy n'est pas suivi dans le temps.** Aucun scan planifié, aucune alerte, aucun KPI. Après le 06/01/2027, la porte le refusera, sauf nouveau scan.
6. **Avis ouverts** : 19 distincts, dont 6 de gravité haute (3 sur la bibliothèque standard de Go 1.26.11), aucun connu comme exploité, aucun trié.
7. **Un rejeu de zéro de la plateforme ne referait pas caddy tel quel.** Il effacerait ses images, ses sources dans Forgejo et sa fermeture, et `rejeu.sh` ne les refait pas. `voie-d.sh` refait encore l'image de build `8c11e856`, dont caddy dépend (lu le 30/12, sur cette branche et sur celle qui prépare Go 1.26.12) ; ce ne sera plus vrai s'il passe à Go 1.26.12.
8. **Signature du tag de caddy non vérifiée** ; le commit est fixé, et la politique de rejeu le dit.
9. **Verdict de la porte** : le Job reste « réussi » même quand `ec` refuse (choix de la 08). Il faut lire la ligne du verdict.

### Ce qui reste ouvert ou en place

**Décisions** : choix 3 (dépendances) et 4 (artefacts de l'amont) non tranchés, sans effet sur caddy ; choix 6 (version inscrite dans la recette) provisoire ; choix 2 à rouvrir à la deuxième application. Le [correctif](correctifs/scanner-version.patch) du scan ne sert qu'au job de caddy, il n'est pas dans le script partagé.

**En service** : les deux tâches de caddy dans la liste revue du cluster, sa déclaration dans ce dépôt.

**Laissé, sans rien qui l'emploie en continu** :

- dans le cluster : l'exécution `c2-caddy-2`, son volume et ses pods, la ConfigMap `scan-config-caddy-1` ;
- dans Zot et Forgejo : les images, la fermeture, les attestations, et les dépôts du miroir et du fork de caddy ;
- dans la VM de rejeu : `/home/replay/caddyrv`.

### Ce que la brique n'a pas montré

Une seule application, en Go, sans npm, en image. Ni rpm, ni deb, ni autre langage, ni ressources Kubernetes. L'exigence « n'importe quel projet dans n'importe quel langage » n'est donc **pas** démontrée, et l'ADR 0007 reste Proposé.

### Effort

**8,0 h** relevées avant ce bilan (écarts d'au plus une heure entre commits), pour 28 h estimées. Le temps sans commit au-delà d'une heure n'est pas compté.

### Pour la suite, sans décision prise

- **À la deuxième application**, le choix 2 se rouvre : une tâche générique, avec une règle de porte qui compare la recette à la déclaration, traiterait la réserve 1. Citer la déclaration dans la provenance traiterait la réserve 2.
- **Avant le 06/01/2027** : refaire le scan de caddy, le planifier, ou accepter que la porte le refuse.
  - **Tranché** (« 1 », verbatim, 2026-12-31T10:21:50Z, sur la question « Veux-tu laisser expirer ces deux scans (1), les refaire (2), ou les refaire et planifier celui de caddy (3) ? ») : on laisse expirer le scan de caddy et celui du deb Ubuntu 24.04. La porte refusera caddy après le 2027-01-06T22:28:17Z ; un nouveau scan est à demander avant toute mesure qui la fait juger caddy. Rien n'est détruit.
- **Chantier suivant** : [question préparée à sec](chantier-suivant-question.md).

## Étapes et estimation

| Étape | Contenu | Accord | Effort estimé |
|---|---|---|---|
| A | Cette note, les cinq choix, le format du fichier et un vérificateur local | Les choix | 4 h |
| B | caddy sur l'hôte : clone à une version publiée, fermeture, deux constructions sans réseau, comparaison | Téléchargements nommés | 4 h |
| B2 | caddy dans Forgejo : miroir, fork, droits, synchronisation | VM, téléchargement par `sc-stockage`, droits Forgejo | 4 h |
| C | Tâches et pipeline à sec, pod d'essai, signature, construction dans la plateforme | VM, pods, signatures, écritures dans Zot | 8 h |
| D | Scan, rejeu, VSA, porte, test négatif, recette d'une autre application (choix 2), bilan | VM, publication de la VSA | 8 h |

Total : **28 h d'effort, soit 0,7 pw** ; la règle des 2× se déclenche à 56 h. **Confiance faible** : seul repère mesuré, 30,6 h d'effort pour la cible Ubuntu 24.04 de la 16. Ces heures sont de l'effort compté entre commits. L'horloge sera plus longue, et mes prévisions d'horloge de la 16 ont été fausses.

**Relevé à la fin de C** : 3,5 h d'effort, par la même méthode que la 16 (écarts d'au plus une heure entre commits), pour 20 h estimées sur A, B, B2 et C.

Points d'arrêt : fin de B (caddy est-il reproductible ?) et fin de C.

## Hors de cette brique

- **Ressources Kubernetes et contrôleur** : après deux ou trois applications tenues par un simple fichier. C'est la demande d'origine ; elle est repoussée, pas abandonnée. Les noms et champs du fichier sont en anglais, comme demandé, pour pouvoir devenir ces ressources.
- **Autres langages** : dépend du choix entre Hermeto et closure, tenu par une autre session.
- **Droits par équipe, portail** : besoins à définir ; docs/01 suppose toujours un seul tenant.
- **Rejeu du rpm** : n'existe pas (05, 16).

*Relue par le conseiller après le premier commit de cette note (`434137c4`), puis après `f115b66f` pour le choix 2 ; les retouches qui ont suivi ne sont pas relues. Son avis sur le choix 2 a été redemandé par le propriétaire le 29/12, avant la décision ; il a relu le banc et son résultat après le passage (`da77b145`), pas les retouches qui ont suivi. Le format et son contrôle ont été relus après leur commit (`0b2b9609`) ; ses corrections (dépôt de sortie lié au nom, lancement hors de la racine, types inattendus) ne sont pas relues.*

*Bilan relu par le conseiller après son enregistrement (`6023f068`) ; les retouches qui ont suivi ne sont pas relues.*
