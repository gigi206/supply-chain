# Étape B : plan et prédictions (écrits avant tout code)

Hôte seul, sans réseau : ni cluster, ni VM, ni Zot, ni signature. Les règles et la déclaration neuves restent des **copies d'essai** ; `porte.rego`, `applications.py` et `applications/caddy.json`, en vigueur, ne changent pas à cette étape.

## Faits relevés avant d'écrire

1. **`ec` remet la valeur à la règle.** `--extra-rule-data clé=valeur` arrive dans les données de la politique, à côté des siennes ([journal](ec-donnee-passage2.log) ; [passage 1](ec-donnee.log) : règle d'essai fausse, récursion). L'option n'accepte pas une liste JSON : des valeurs simples seulement. **Elle peut aussi remplacer une valeur de la politique** (`allowed_builder_ids`, vu). Qui écrit le Job choisit déjà le fichier de politique : pas de pouvoir neuf, mais à savoir.
2. **Les paramètres et le bundle de chaque tâche sont dans la provenance signée** de `c2-caddy-2`, relue.
3. **Une image publiée par des TaskRun lancés seuls** n'aurait pas de provenance de PipelineRun. La bibliothèque écarte les provenances de TaskRun, et `porte.taches_vues` refuse quand aucune tâche n'est vue. Lu ; à mesurer (R-9).

## Ce qui sera écrit

**Tâche commune `construire-image`** : même nom, donc même coupure réseau et même obligation de Kata. Paramètres neufs :

- `recette` (texte du Dockerfile) et `recette-sha256` : la tâche refuse un texte qui ne donne pas cette empreinte. Tekton et Kubernetes remplacent les formes `$(…)` dans un texte ; l'empreinte détecte toute altération ;
- `builder` : empreinte de l'image de build, comparée à celle reçue de la préparation ;
- `version` ; `racine-mo` : taille du tmpfs de BuildKit, bornée à 4096.

Le contexte `deps` n'est donné à BuildKit que si la préparation a posé une fermeture.

**Tâche commune `preparer-entrees`** : celle de caddy, qui accepte en plus `fermeture: aucune`. Elle ne rend alors aucun résultat de fermeture. Il y aura donc **deux** tâches communes à signer et non une ; aucune n'est propre à valkey.

**Règle `porte.recette_declaree`** : l'image est comparée à ce que sa déclaration annonce. Valeurs passées par `--extra-rule-data`, depuis la déclaration approuvée, comme la source attendue aujourd'hui :

- `attendu_recette` et `attendu_builder` : comparés aux paramètres de **chaque** `construire-image` de la provenance ;
- ou `attendu_tache` : empreinte de la tâche elle-même, pour caddy tel qu'il est publié (sa recette est dans sa tâche) ;
- **sans valeur attendue, refus**, sauf pour les images hors déclaration, nommées dans la règle : `builds/sample-app` ;
- une image déclarée sans aucune `construire-image` dans sa provenance est refusée.

La voie deb n'est pas touchée (`construire-deb`).

**`porte.fermeture_plateforme`** : `attendu_fermeture=aucune` lève l'exigence, pour la voie image seulement, et seulement si la préparation a reçu `fermeture: aucune` et n'a rendu aucune fermeture. `attendu_fermeture` est obligatoire pour une image déclarée (`gomod` ou `aucune`).

**Déclaration** : forme neuve de recette, `{file, digest, builder}`, et `closures: []` admis avec elle seule. L'ancienne forme reste lue.

## Prédictions

Règles (`ec opa eval`, provenances réelles de caddy et de `sample-app`, modifiées à la main pour les cas neufs ; `ec opa test` pour les tests) :

| N° | Cas | Attendu |
|---|---|---|
| R-1 | Les 39 tests existants de la porte | Tous passent, sans y toucher |
| R-2 | `sample-app`, sans valeur attendue | Admise |
| R-3 | caddy publié (`c2-caddy-2`), `attendu_tache` de sa déclaration, `gomod` | Admis |
| R-4 | caddy, sans valeur attendue | `porte.recette_declaree` |
| R-5 | Source de caddy construite par la tâche de `sample-app` (réserve 1 de la 21), `attendu_tache` de caddy | `porte.recette_declaree` ; admis aujourd'hui |
| R-6 | Tâche commune, bonnes recette et image de build | Admis |
| R-7 | Tâche commune : recette absente ; autre recette ; autre image de build ; deux `construire-image` dont une mauvaise | `porte.recette_declaree` à chaque fois |
| R-8 | `aucune` déclarée et fermeture absente ; `aucune` déclarée et fermeture présente ; `gomod` déclaré et fermeture absente ; `aucune` pour `sample-app` ; `aucune` pour un deb | Admis ; refus ; refus ; refus ; refus |
| R-9 | Provenances de TaskRun seules | `porte.taches_vues` |
| R-10 | Chaque condition neuve retirée tour à tour | Au moins un test échoue |

Tâche :

| N° | Cas | Attendu |
|---|---|---|
| T-1 | Recette de caddy en paramètre, vrai script de la tâche | Image `df740531` |
| T-2 | Texte de la recette modifié, empreinte inchangée | Refus avant construction |
| T-3 | `builder` différent de l'image reçue | Refus avant construction |
| T-4 | `racine-mo` : 2048 ; 8192 ; `4096; id` | Taille lue 2048 ; refus ; refus |
| T-5 | Sans fermeture, recette d'essai en C (`gcc`), image `sbuild-debian13` | Construit, binaire qui s'exécute : la tâche ne suppose pas Go |
| T-6 | `preparer-entrees` avec `aucune` | Aucun résultat de fermeture, pas de dossier `deps` |

**Point d'arrêt** : si R-5, R-7 ou T-1 échoue, le choix 2 est reposé au propriétaire.

**Ce que l'étape B ne prouvera pas** : le vrai `ec validate image` avec la politique entière, Kata, BuildKit v0.34.1 et Tekton (remplacement des paramètres compris). Tout cela vient à l'étape D.
