# Deuxième application : note de cadrage (rien n'est construit)

Suite de la [brique 21](../21-applications/README.md), qui reste close, et de l'[ADR 0007](../../../docs/adr/0007-constructions-agnostiques.md) (Proposé). Exigence du propriétaire du 10/11/2026 : « on doit pouvoir build n'importe quel projet dans n'importe quel langage ».

## Ouverture

Ouverte sur « 1 », verbatim (2026-12-31T11:04:33Z), à la question « Quel chantier ouvre-t-on : une deuxième application (1), la brique 12 (2), ou Traefik (3) ? » ([fiche](../21-applications/chantier-suivant-question.md)). Cette réponse ouvre **cette note, rien de plus** : ni téléchargement, ni construction, ni VM, ni objet dans le cluster, ni signature.

Le numéro 22 est **proposé**. La brique n'est inscrite ni au README racine ni dans docs/03 tant que son seuil et son estimation ne sont pas validés.

Note écrite le 2026-12-31T11:06:42Z. Lectures : le dépôt, le cache de l'hôte et les fichiers de packaging tirés le 10/12. Aucun réseau, cluster non relu.

## Ce que caddy a appris

| Constat | Preuve |
|---|---|
| Seule la tâche `construire-image` porte la recette. `preparer-entrees` (version caddy) ne nomme pas caddy et reçoit déjà la fermeture et l'image de build en paramètres | [tâche](../21-applications/taches/preparer-entrees.yaml), [recette](../21-applications/taches/construire-image.yaml) |
| Entre les deux recettes, ce qui change vraiment : les options de `go build`, le chemin compilé, le nom du binaire, la version et la taille d'un tmpfs | Comparaison des deux tâches signées |
| L'image de build est **inscrite dans** `construire-image`. Chaque montée de Go demande donc de signer une tâche par application. Le passage à Go 1.26.12 l'a fait pour `sample-app` ; caddy est resté en 1.26.11 | Ligne 76 de la tâche de caddy ; [liste revue](../08-trust-plane/politique/porte/taches.yml) |
| **Les paramètres d'une tâche sont dans la provenance signée.** Ceux de caddy y sont : `version` pour la construction ; `depot`, `commit`, `fermeture`, `version`, `builder` pour la préparation. Une règle de la porte peut donc les juger | Provenance de `c2-caddy-2`, relue dans le cache |
| Le rejeu de caddy vient de copies modifiées des outils de `sample-app` (384 lignes de générateur) | [générateur](../21-applications/rejeu-caddy-copie.py) |

**Correction d'une phrase de la 21.** Son README dit que l'option (b) « serait aussi la seule des deux à lier la recette à l'application ». C'est inexact : une règle qui compare l'empreinte de `construire-image` à celle de la déclaration les lierait aussi avec l'option (a). La déclaration porte déjà cette empreinte, et `ec` sait recevoir une valeur attendue (`--extra-rule-data`, lu dans son aide, non essayé). Il y a donc **deux problèmes séparés** :

1. **Lier** la recette à l'application : il manque une règle, quelle que soit l'option.
2. **Passer à l'échelle** : ne plus signer une tâche par application et par montée d'outil.

## Choix à trancher, un par question

### Choix 2, rouvert : où vit la recette

| | (a) Une tâche signée par application | (b) Une tâche commune, recette en paramètre | (c) Une tâche commune par langage, avec quelques réglages |
|---|---|---|---|
| Principe | Celui de caddy | Le texte du Dockerfile et l'image de build sont donnés à la tâche ; ils entrent dans la provenance signée. La porte les compare à la déclaration approuvée | La tâche garde un Dockerfile fixe (Go, par exemple) ; l'application ne règle que le chemin, les options et la version |
| Langages | Tous | Tous, si leurs dépendances peuvent être figées | Un modèle à écrire et signer par langage |
| Nouvelle application | Une signature, une ligne de liste revue, une pose | Une déclaration approuvée | Une déclaration approuvée, si le modèle convient |
| Montée de Go | Une signature par application | Une déclaration à changer par application | Une signature par langage |
| Règle de porte à ajouter | Une, pour lier | Une, **obligatoire** : sans elle, n'importe quelle recette passerait | Une, obligatoire, sur les réglages |
| Risque propre | Le nombre de tâches à relire | Tout repose sur la règle neuve et sur la relecture de la déclaration | Les projets qui sortent du modèle |

**Recommandation : (b).** C'est la seule qui réponde à « n'importe quel langage » sans une signature par application. L'approbation ne disparaît pas : elle passe de la liste revue à la déclaration, dans ce même dépôt.

Ce que (b) **garde** : construction sous Kata et sans réseau, sous le nom `construire-image`, entrées en lecture seule, provenance signée.
Ce que (b) **change** : la règle neuve modifie la politique de la porte dans le cluster. C'est un accord à part.
Ce que (b) **ne règle pas** : la déclaration reste un fichier de ce dépôt, avec un seul administrateur. Et la porte juge après coup : une construction non déclarée peut toujours être lancée, elle est refusée ensuite.

**À prouver sur l'hôte avant toute signature** : la règle refuse une recette absente, modifiée ou d'une autre application, et une image de build non déclarée ; elle refuse aussi l'ancienne tâche de `sample-app` quand on juge caddy (réserve 1 de la 21). `sample-app` reste admise. En cas d'échec, le choix est reposé.

### Ensuite : quelle application

À poser après le choix 2. Avis à ce stade, sans mesure :

| Candidat | Ce qu'il apprendrait | Ce qui manque |
|---|---|---|
| **valkey** (C) | Un autre langage que Go, sans gestionnaire de dépendances : ses bibliothèques sont dans son dépôt | Trois points neufs : voir plus bas |
| ripgrep (Rust) | Un autre langage, avec un gestionnaire de dépendances | L'outil : le type cargo n'est ni activé ni mesuré, et le choix entre Hermeto et closure touche l'autre session. Une image de build Rust |
| httpie (Python) | Idem | Le type pip, ni activé ni mesuré. Une image de build Python |
| prometheus (Go et npm) | Deux jeux de dépendances dans une application | Construire l'interface dans la plateforme ; `web/dist` de `sample-app` vient encore de l'hôte |
| Une autre application Go | La tâche commune, au moindre prix | Rien de connu, mais n'apprend rien sur les langages |

**valkey pose trois questions que Go cachait** :

1. **La porte refuse toute construction sans fermeture de dépendances** (`porte.fermeture_plateforme`). Il faudra pouvoir déclarer « aucune dépendance », et le prouver plutôt que l'affirmer.
2. **Le scan serait probablement aveugle.** Le nom valkey n'apparaît pas dans le binaire de Syft 1.38.0, et un programme C n'a pas de liste de modules comme Go. Les bibliothèques copiées dans son dépôt (jemalloc, Lua) auraient le même défaut. C'est le choix 6 qui revient.
3. **L'image de build** : `sbuild-debian13`, déjà dans Zot, contient gcc et make (`paquets.txt` de la 06). Suffit-elle ? Non essayé.

caddy servirait en plus de **témoin** : reconstruit par la tâche commune, il doit redonner `df740531`, au bit près.

### Choix 6, rouvert : la version visible au scan

À poser avec l'application retenue. Pour du C, inscrire la version dans la recette ne suffit sans doute pas. Piste : la déclarer, vérifier qu'elle est le tag du commit construit, et refuser une image dont le SBOM ne montre pas l'application.

## Seuil proposé (à valider)

1. Une deuxième application réelle, dans un autre langage que Go, est construite en image par la plateforme depuis une déclaration approuvée avant, admise par la porte avec tous ses contrôles, et rejouée au bit près dans le domaine de replay, 24 h au moins après.
2. La **même** tâche signée reconstruit caddy au bit près (`df740531`). Aucune tâche n'est signée pour la seule deuxième application.
3. La porte refuse la recette d'une autre application, une recette modifiée et une image de build non déclarée. `sample-app` reste admise.

Le point 1 suppose un choix d'application qui n'est pas fait. Si une application Go est retenue, il est à réécrire.

## Étapes et estimation (à valider)

| Étape | Contenu | Accords à demander | Effort |
|---|---|---|---|
| A | Cette note, les choix | Les choix | 1 h |
| B | Règle de la porte et tâche commune sur l'hôte, caddy en témoin | Aucun : local, sans réseau | 3 h |
| C | Deuxième application sur l'hôte | Téléchargement des sources | 3 h |
| D | Forgejo, pod d'essai, signature, politique, construction | VM, signature, pose dans le cluster, écritures dans Zot | 4 h |
| E | Scan, rejeu après 24 h, VSA, porte, refus, bilan | VM, descellement, publication de la VSA | 4 h |

Total : **15 h d'effort, soit environ 0,4 pw** ; décision du propriétaire au-delà de 30 h. Même méthode que la 21 (écarts d'au plus une heure entre commits). Seul repère : caddy, 8,0 h relevées pour 28 h estimées. **Confiance faible** : la règle, le langage et la version au scan sont neufs. L'horloge sera plus longue, avec les 24 h du rejeu.

**Points d'arrêt** : fin de B (la règle lie-t-elle vraiment ?) et fin de C (l'application est-elle reproductible et visible au scan ?).

## Hors de cette note

- Ressources Kubernetes et contrôleur, rpm et deb, droits par équipe.
- Choix entre Hermeto et closure.
- Migration de `sample-app` vers la tâche commune : à voir après le bilan.
