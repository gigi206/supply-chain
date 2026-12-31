# Brique 22 : deuxième application (valkey)

Suite de la [brique 21](../21-applications/README.md), qui reste close, et de l'[ADR 0007](../../../docs/adr/0007-constructions-agnostiques.md) (Proposé). Exigence du propriétaire du 10/11/2026 : « on doit pouvoir build n'importe quel projet dans n'importe quel langage ».

## Ouverture

Ouverte sur « 1 », verbatim (2026-12-31T11:04:33Z), à la question « Quel chantier ouvre-t-on : une deuxième application (1), la brique 12 (2), ou Traefik (3) ? » ([fiche](../21-applications/chantier-suivant-question.md)). Cette réponse ouvre **cette note, rien de plus** : ni téléchargement, ni construction, ni VM, ni objet dans le cluster, ni signature.

**Seuil et estimation validés** par le propriétaire, **sans le délai de 24 h avant le rejeu** (« 2 », verbatim, 2026-12-31T14:49:28Z, sur la question « Valides-tu ce seuil et cette estimation de 18 h : oui avec les 24 h avant le rejeu (1), oui sans les 24 h (2), ou veux-tu les modifier (3) ? »). La brique est inscrite au README racine et dans docs/03. L'étape B (hôte, sans réseau) est ouverte ; téléchargements, signatures, VM et cluster restent à demander.

Note ouverte le 2026-12-31T11:06:42Z, complétée le même jour. Lectures : le dépôt, le cache de l'hôte et les fichiers de packaging tirés le 10/12. Aucun réseau, cluster non relu.

## Ce que caddy a appris

| Constat | Preuve |
|---|---|
| Seule la tâche `construire-image` porte la recette. `preparer-entrees` (version caddy) ne nomme pas caddy et reçoit déjà la fermeture et l'image de build en paramètres | [tâche](../21-applications/taches/preparer-entrees.yaml), [recette](../21-applications/taches/construire-image.yaml) |
| Entre les deux recettes, ce qui change vraiment : les options de `go build`, le chemin compilé, le nom du binaire, la version et la taille d'un tmpfs | Comparaison des deux tâches signées |
| L'image de build est **inscrite dans** `construire-image`. Chaque montée de Go demande donc de signer une tâche par application. Le passage à Go 1.26.12 l'a fait pour `sample-app` ; caddy est resté en 1.26.11 | [Tâche signée de caddy](../21-applications/taches/construire-image.signee.yaml), lignes 35 et 76 ; [liste revue](../08-trust-plane/politique/porte/taches.yml) |
| **Les paramètres d'une tâche sont dans la provenance signée.** Ceux de caddy y sont : `version` pour la construction ; `depot`, `commit`, `fermeture`, `version`, `builder` pour la préparation. Une règle de la porte peut donc les juger | Provenance de `c2-caddy-2`, relue dans le cache |
| caddy a déjà **deux pipelines signées à lui**. Celle de construction fixe la version, la fermeture, l'image de build et le dépôt de sortie ; qui la lance ne choisit que le commit | [pipelines](../21-applications/pipelines/caddy.yaml) |
| Le rejeu de caddy vient de copies modifiées des outils de `sample-app` (384 lignes de générateur) | [générateur](../21-applications/rejeu-caddy-copie.py) |

**Correction d'une affirmation de la 21** (lu, non mesuré ; elle y figure deux fois). Son README dit que l'option (b) « serait aussi la seule des deux à lier la recette à l'application ». C'est inexact : une règle qui compare l'empreinte de `construire-image` à celle de la déclaration les lierait aussi avec l'option (a). La déclaration porte déjà cette empreinte, et `ec` sait recevoir une valeur attendue (`--extra-rule-data`, lu dans son aide, non essayé). Il y a donc **deux problèmes séparés** :

1. **Lier** la recette à l'application : il manque une règle, quelle que soit l'option.
2. **Passer à l'échelle** : ne plus signer une tâche par application et par montée d'outil.

## Choix à trancher, un par question

### Choix 2, rouvert : où vit la recette

| | (a) Dans une tâche signée par application | (b) Dans la pipeline signée de l'application | (c) Dans la déclaration seule |
|---|---|---|---|
| Principe | Celui de caddy | Une tâche commune reçoit la recette et l'image de build en paramètres. La pipeline signée de l'application les fixe, comme elle fixe déjà la version | Une tâche **et** une pipeline communes. Le script de lancement donne tout depuis la déclaration |
| Une recette non approuvée peut-elle tourner ? | Non : tâche non signée, refusée avant exécution | **Non par une pipeline** : non signée, refusée avant exécution. **Oui par un TaskRun direct** : l'admission l'accepte vers toute tâche signée, et il donnerait la recette lui-même, pour qui a le droit d'en créer ([admission](../08-trust-plane/politique/admission.yaml), lue) | **Oui**, dans le pod privilégié sous Kata et sans réseau ; la porte ne refuse l'image qu'après |
| À signer pour une nouvelle application | Une tâche, une pipeline de construction, une de prefetch | Une pipeline de construction, une de prefetch | Rien |
| Liste revue et pose dans le cluster | Une fois par application | Une fois, pour la tâche commune | Une fois, pour la tâche commune |
| Montée de Go | Une tâche et une pipeline par application | Une pipeline par application | Une déclaration par application |
| Règle de porte à ajouter | Une, pour lier | Une, **obligatoire** : la porte ne juge pas quelle pipeline a servi, et la tâche commune accepte toute recette | La même, et elle devient la seule barrière |

Reste par application dans les trois cas : le miroir et le fork dans Forgejo, la déclaration, le scan, la politique de rejeu.

**Recommandation : (b).** Elle retire la tâche par application et garde la vérification avant exécution sur le chemin normal, celui des pipelines. Elle prépare (c) : la tâche commune et la règle seraient les mêmes, seule la pipeline changerait. Une tâche commune par langage, avec un Dockerfile figé et quelques réglages, est écartée : chaque langage demanderait son modèle, et les projets qui en sortent resteraient dehors.

- **Ce que (b) garde** : construction sous Kata et sans réseau, sous le nom `construire-image`, entrées en lecture seule, tâches et pipelines signées.
- **Ce que (b) change** :
  - la règle neuve modifie la politique de la porte dans le cluster : accord à part ;
  - le TaskRun direct devient un chemin pour une recette non approuvée ; la porte le jugerait après coup. Dans les droits versionnés de `builds`, les comptes de service des déclencheurs et du rattrapage ne créent que des PipelineRuns ; il reste l'administrateur (cluster non relu). Interdire les TaskRuns directs vers cette tâche serait un second changement de politique, à demander à part ;
  - la déclaration change de format : son empreinte de recette désigne aujourd'hui la tâche, et serait la même pour toutes les applications. Champs neufs, `applications.py` et ses tests à revoir. `applications/caddy.json`, en vigueur, n'est pas touchée sans accord ;
  - ce que la règle compare reste à trancher à l'étape B : le texte de la recette et l'image de build, ou l'empreinte de la pipeline.
- **Ce que (b) ne règle pas** : la déclaration reste un fichier de ce dépôt, avec un seul administrateur. Ajouter une application demande encore deux signatures.

**À prouver sur l'hôte avant toute signature** :

- la règle refuse une recette absente, modifiée ou d'une autre application, et une image de build non déclarée ;
- jugée sur caddy, elle refuse la tâche de `sample-app` (réserve 1 de la 21) ; `sample-app` reste admise ;
- la tâche commune accepte des tailles différentes selon l'application (tmpfs de BuildKit, mémoire et processeur) ;
- avec la recette de caddy, elle redonne `df740531`.

En cas d'échec, le choix est reposé.

**Décision du propriétaire : (b)**, « 2 », verbatim (2026-12-31T12:39:56Z), à la question « Où veux-tu mettre la recette de chaque application : dans une tâche signée par application (1), dans la pipeline signée de l'application avec une tâche commune (2, recommandé), ou dans la déclaration seule (3) ? ». Elle fixe le principe : ni signature, ni politique du cluster, ni VM. Le choix 2 de la 21, (a), reste celui de caddy tant que la tâche commune n'est pas signée.

**Deux conditions du conseiller** (relecture du 31/12, après `4f5275ff`), attachées à cette décision :

1. **Avant de signer la tâche commune (étape D)**, relire dans le cluster qui peut créer un TaskRun dans `builds`. Cette lecture se demande. Dans les fichiers, les opérateurs n'ont que la lecture ([droits](../08-trust-plane/politique/droits.yaml)), et la clé qui signe les tâches est sur l'hôte, chez l'administrateur. Celui qui pourrait lancer ce TaskRun peut donc déjà signer une tâche : (b) ne lui ouvre rien de neuf. Lu, non mesuré.
2. **À l'étape B, essayer d'abord la comparaison des paramètres de la tâche** (recette et image de build) dans la provenance, plutôt que l'empreinte de la pipeline. Elle devrait juger de la même façon une pipeline et un TaskRun direct ; l'empreinte de la pipeline ne couvrirait pas le second. À prouver sur l'hôte.

### Quelle application : valkey

Posé après le choix 2. Avis sans mesure, fait de lectures :

| Candidat | Ce qu'il apprendrait | Ce qui manque |
|---|---|---|
| **valkey** (C) | Un autre langage que Go, sans gestionnaire de dépendances : ses bibliothèques sont dans son dépôt | Quatre points neufs : voir plus bas |
| ripgrep (Rust) | Un autre langage, avec un gestionnaire de dépendances | L'outil : le type cargo n'est ni activé ni mesuré, et le choix entre Hermeto et closure touche l'autre session. Une image de build Rust, à télécharger et à juger au doc 04. Une tâche et une pipeline de prefetch à signer |
| httpie (Python) | Idem | Le type pip, ni activé ni mesuré. Une image de build Python |
| prometheus (Go et npm) | Deux jeux de dépendances dans une application | Construire l'interface dans la plateforme ; `web/dist` de `sample-app` vient encore de l'hôte |
| Une autre application Go | La tâche commune, au moindre prix | Rien de connu, mais n'apprend rien sur les langages |

**valkey pose quatre questions que Go cachait** :

1. **La porte refuse toute construction sans fermeture de dépendances** (`porte.fermeture_plateforme`). Il faudra pouvoir déclarer « aucune fermeture externe ». Ce n'est pas « aucune dépendance » : valkey embarque les siennes, huit selon le `.spec` de Fedora. La preuve existe en partie : la construction tourne sans réseau, donc rien d'autre que le dépôt et l'image de build ne peut y entrer. Cette forme viendrait de la déclaration approuvée, jamais d'un paramètre de qui lance ; elle serait posée avec la règle du choix 2, dans le même changement de politique. **ripgrep et httpie touchent la même règle** : elle ne connaît que `gomod` et `deb` (`_attendues` de [porte.rego](../08-trust-plane/politique/porte/porte.rego)).
2. **Le scan serait probablement aveugle.** Le nom valkey n'apparaît pas dans le binaire de Syft 1.38.0, et un programme C n'a pas de liste de modules comme Go. Les bibliothèques copiées dans son dépôt (jemalloc, Lua) auraient le même défaut. C'est le choix 6 qui revient. Le [script de scan](../07a-sbom-grype/politique/scanner.sh) refuse un artefact où il ne trouve aucun paquet versionné : valkey seul dans une image vide serait probablement **refusé**. Sur une base Debian, il passerait grâce aux paquets de la base, **sans que valkey soit vu**. Lu, non mesuré.
   - **Correction du 31/12, mesurée à l'étape C** : même dans une image vide, il ne serait pas refusé. Une bibliothèque de gcc copiée avec lui suffit au garde-fou, et valkey n'est pas vu ([résultats](resultats/c-resultats.md)).
   - **Ce qui le rendrait visible, mesuré le 31/12** avec Grype 0.104.1, hors ligne, base du 30/11 ([script](valkey-grype.py), [journal](resultats/valkey-grype.log)) : un composant valkey 8.0.0 écrit à la main donne 19 à 21 avis s'il porte un CPE, 22 avec la purl `bitnami`, **0 avec une purl `github` ou `generic`**. Un nom et une version ne suffisent donc pas.
   - **Limites** : ce composant serait inscrit depuis la déclaration, pas observé dans l'image. Il faudrait retoucher `scanner.sh`, qui sert à tous les scans planifiés. Que ses étapes gardent le CPE n'est pas vérifié. La version 9.2.1 donne 0 avis dans cette base.
3. **L'image de build** : `sbuild-debian13` (`627a3614`), poussée dans Zot par la 06, est aussi sur l'hôte, empreintes relues le 31/12. **Correction du 31/12 : elle ne convient pas.** Cette note disait qu'elle contient gcc et make ; `gcc` est en fait dans une archive rangée dans l'image, et l'image est trop grosse pour la tâche. L'étape B en a tiré une image faite de cette seule archive (gcc 14, make, sans python3) : [résultats](resultats/b-resultats.md). Suffit-elle à valkey ? Non essayé.
4. **L'image d'exécution.** caddy tient seul dans une image vide (`FROM scratch`). valkey, en C, demande un lien statique ou une image de base avec la glibc, à épingler et à tenir à jour. Non essayé.

Deux autres risques, lus dans les Makefile tirés le 10/12 (branche de développement, pas une version publiée) :

- **Reproductibilité** : `src/Makefile` lance `mkreleasehdr.sh`, qui écrit un en-tête de version. Ce script n'est pas dans le cache : à lire à l'étape C, pour savoir s'il inscrit le nom de la machine, la date ou l'état git.
- **Réseau** : `deps/Makefile` lance un `git clone` (gtest-parallel) pour les tests. La construction n'en a pas besoin ; la recette ne doit pas appeler cette cible.

Périmètre de l'essai : le serveur et ses outils, sans TLS, sans systemd et sans zstd. TLS et zstd sont absents par défaut ; systemd est cherché sur la machine de construction : la recette doit écrire `USE_SYSTEMD=no`. La suite de tests de valkey n'est pas jouée ; un démarrage et une commande `PING` tiennent lieu d'essai. Le code n'est jamais modifié : ce qu'il faut régler passe par la recette.

**Décision du propriétaire : valkey**, « 1 », verbatim (2026-12-31T14:05:25Z), à la question « Quelle deuxième application veux-tu : valkey (1, recommandé), ripgrep (2), httpie (3), prometheus (4) ou une autre application Go (5) ? ». Elle n'autorise aucun téléchargement.

**Avis : valkey**, pour son prix et non pour la règle de porte, que ripgrep et httpie touchent aussi. ripgrep ajouterait une tâche de prefetch à signer, une image Rust à télécharger et à juger, et un choix d'outil qui touche l'autre session.

**Limite à accepter avec valkey** : il prouve un autre langage et la recette en paramètre, pas un autre gestionnaire de dépendances. cargo, pip et npm resteraient non prouvés face à l'exigence du 10/11.

### Choix 6, rouvert : la version visible au scan

À poser à la fin de l'étape C, quand on saura ce que Syft voit de valkey. Pour du C, inscrire la version dans la recette ne suffit sans doute pas. Piste : la déclarer, vérifier qu'elle est le tag du commit construit, et refuser une image dont le SBOM ne montre pas l'application.

### Rejeu : des outils communs, ou une copie de plus

Troisième point renvoyé à la deuxième application. `rebuild.sh` recompile aussi le binaire avec Go, hors de BuildKit : ce contrôle n'a pas d'équivalent tout prêt pour un autre langage.

- Outils communs, qui lisent la recette et l'image de build dans la provenance signée. Le contrôle hors de BuildKit deviendrait facultatif, et son absence serait dite dans l'attestation.
- Copie de plus, inscrite comme réserve.

À poser à la fin de l'étape B. Avis : outils communs, sinon le coût par application reste.

**Décision du propriétaire : outils communs**, « 1 », verbatim (2026-12-31T15:33:39Z), à la question « Veux-tu des outils de rejeu communs (1, recommandé) ou une copie de plus pour valkey (2) ? ». Les cinq conditions du conseiller, dont le repli, sont dans les [résultats de l'étape B](resultats/b-resultats.md). À écrire à l'étape E.

## Seuil (validé le 31/12/2026)

1. **valkey construit, admis, rejoué.** Une version publiée de valkey est construite en image par la plateforme depuis une déclaration approuvée avant, sans modifier son code. Le scan voit valkey : son SBOM le nomme sous une forme pour laquelle Grype rend au moins un avis quand la version est ancienne (témoin positif). La porte l'admet avec tous ses contrôles. L'image est rejouée au bit près dans le domaine de replay. Le propriétaire a levé le délai de 24 h pour cette brique ; la règle du projet ne change pas pour le reste.
2. **Une seule tâche pour les deux applications.** La tâche commune reconstruit caddy au bit près (`df740531`), sur l'hôte puis en pod d'essai, sans rien publier : une construction publiée ajouterait à cette image une provenance neuve, que la porte jugerait à la place de l'ancienne. Aucune tâche n'est signée pour valkey seul.
3. **La recette est liée à l'application.** La vraie porte refuse une image réellement construite avec une recette autre que celle de la déclaration. C'est ce qui manquait à la 21 ; l'essai demande une pipeline signée, sous un nom d'essai, dont le bundle est retiré de Zot ensuite, sous accord. `sample-app` reste admise par la vraie porte.
4. **« Aucune fermeture externe » n'ouvre pas de trou.** Mesuré sur les règles : une application qui a une fermeture et ne la donne pas reste refusée ; seule une application déclarée ainsi passe sans fermeture. Les autres refus (recette modifiée, image de build non déclarée) sont mesurés de la même façon.

**Hors du seuil, à inscrire comme réserves** : cargo, pip et npm ; les bibliothèques copiées dans le dépôt de valkey (jemalloc, Lua et autres), que le scan ne verra sans doute pas ; les tests de valkey ; TLS ; rpm et deb.

## Avancement

**Étape B faite le 31/12/2026**, sur l'hôte, sans réseau ([résultats](resultats/b-resultats.md)). La règle refuse sur les provenances une image d'une autre recette que celle déclarée ; la tâche commune redonne caddy au bit près (`df740531`) ; une application sans fermeture passe, et elle seule. Rien n'est appliqué ni signé. Restent à prouver à l'étape D : Tekton, Kata et la vraie porte.

**Étape C faite le 31/12/2026**, sur l'hôte ([résultats](resultats/c-resultats.md)). Sources de valkey 9.2.2 tirées de `github.com` (« 1 », verbatim, 2026-12-31T15:36:22Z, à la question « Veux-tu que je télécharge les sources de la dernière version stable de valkey depuis github.com : oui (1), ou pas maintenant (2) ? »). Deux constructions identiques (`c80e5126`, image provisoire) ; le serveur répond dans son image. valkey est invisible au scan en service ; un SBOM dans l'image le rend visible, si le scan est retouché (mesuré avec une image d'essai). **Choix 6 posé au propriétaire.** À décider avant l'étape D : la glibc livrée a 14 avis déjà corrigés chez Debian, 0 KEV.

## Étapes et estimation (validées le 31/12/2026)

| Étape | Contenu | Accords à demander | Effort |
|---|---|---|---|
| A | Cette note, les choix | Les choix | 1 h |
| B | Règles de la porte (recette liée, aucune fermeture externe) et tâche commune sur l'hôte, caddy en témoin. Les essais lisent des copies d'exemple, pas `applications/caddy.json`, qui est en vigueur | Aucun : local, sans réseau (image de build de caddy présente, empreintes relues) | 4 h |
| C | valkey sur l'hôte : recette, image d'exécution, version au SBOM, deux constructions identiques | Téléchargement des sources ; image de base d'exécution, sauf lien statique ou base déjà produite par la plateforme | 3 h |
| D | Forgejo, pod d'essai, signature, politique, construction | VM, lecture de qui peut créer un TaskRun (condition 1 du choix 2), signature des deux tâches communes, pose dans le cluster, écritures dans Zot (image de build pour le C comprise) | 4 h |
| E | Outils de rejeu, scan, rejeu, VSA, porte, refus, bilan | VM, descellement, retouche du script de scan en service, publication de la VSA | 6 h |

Total : **18 h d'effort, soit environ 0,45 pw** ; décision du propriétaire au-delà de 36 h. Même méthode que la 21 (écarts d'au plus une heure entre commits). Seul repère : caddy, 8,0 h relevées pour 28 h estimées. **Confiance faible** : la règle, le langage et la version au scan sont neufs.

**Points d'arrêt** : fin de B (la règle lie-t-elle vraiment ?) et fin de C (l'application est-elle reproductible et visible au scan ?).

## Hors de cette note

- Ressources Kubernetes et contrôleur, rpm et deb, droits par équipe.
- Choix entre Hermeto et closure.
- Migration de `sample-app` vers la tâche commune : à voir après le bilan.

*Relue par le conseiller après `4a0360ff`, `be80e1fb`, `4f5275ff`, `6173d4f2` (application) et `ef21db23` (seuil et estimation), corrigée chaque fois selon ses remarques. Les corrections qui ont suivi `ef21db23`, mesure de Grype comprise, ne sont pas relues.*
