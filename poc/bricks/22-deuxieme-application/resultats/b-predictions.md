# Étape B : plan et prédictions (écrits avant tout code)

Hôte seul, sans réseau : ni cluster, ni VM, ni Zot, ni signature. Les règles et la déclaration neuves restent des **correctifs non appliqués** (`correctifs/*.patch`), joués sur des copies ; `porte.rego`, `applications.py` et `applications/caddy.json`, en vigueur, ne changent pas à cette étape.

## Faits relevés avant d'écrire

1. **`ec` remet la valeur à la règle.** `--extra-rule-data clé=valeur` arrive dans les données de la politique, à côté des siennes ([journal](ec-donnee-passage2.log) ; [passage 1](ec-donnee.log) : règle d'essai fausse, récursion). L'option n'accepte pas une liste JSON : des valeurs simples seulement. **Elle peut aussi remplacer une valeur de la politique** (`allowed_builder_ids`, vu). Qui écrit le Job choisit déjà le fichier de politique : pas de pouvoir neuf, mais à savoir.
2. **Les paramètres et le bundle de chaque tâche sont dans la provenance signée** de `c2-caddy-2`, relue.
3. **Une image publiée par des TaskRun lancés seuls** n'aurait pas de provenance de PipelineRun. La bibliothèque écarte les provenances de TaskRun, et `porte.taches_vues` refuse quand aucune tâche n'est vue. Lu ; à mesurer (R-9).

4. **Les tags de valkey n'ont pas de `v`** (adresse de l'archive dans le `.spec` de Fedora : `9.2.2`). La tâche de caddy exige `v` : le motif devient `v?[0-9]+.[0-9]+.[0-9]+`.
5. **La porte a 39 tests, tous verts** sur les règles d'aujourd'hui (relevé avant toute modification).

## Ce qui sera écrit

**Tâche commune `construire-image`** : même nom, donc même coupure réseau et même obligation de Kata. Paramètres neufs :

- `recette` (texte du Dockerfile) et `recette-sha256` : la tâche refuse un texte qui ne donne pas cette empreinte. Tekton et Kubernetes remplacent les formes `$(…)` dans un texte ; l'empreinte détecte toute altération ;
- `builder` : empreinte de l'image de build, comparée à celle reçue de la préparation ;
- `version`, avec ou sans `v` ; `racine-mo` : taille du tmpfs de BuildKit, bornée à 4096. Mémoire et processeur restent **figés par la tâche** (6 Gi, 2) : la note espérait les faire varier, la pipeline ne le peut pas.

Le contexte `deps` n'est donné à BuildKit que si la préparation a posé une fermeture.

**Tâche commune `preparer-entrees`** : celle de caddy, qui accepte en plus `fermeture: aucune`. Elle ne rend alors aucun résultat de fermeture. Il y aura donc **deux** tâches communes à signer et non une ; aucune n'est propre à valkey.

**Règle `porte.recette_declaree`** : l'image est comparée à ce que sa déclaration annonce. Les valeurs passent par `--extra-rule-data`, depuis la déclaration approuvée, comme la source attendue aujourd'hui. Chacune doit être une chaîne `sha256:` complète ; toute autre forme est refusée.

- **Quand elle juge** : dès que la provenance contient `construire-image`, ou qu'une valeur attendue est donnée. Les deb et les rpm, sans l'un ni l'autre, ne sont pas touchés.
- **`attendu_tache`, toujours exigée** : empreinte de la tâche de construction. Elle suffit pour caddy tel qu'il est publié, dont la recette est dans la tâche. Elle empêche aussi une autre tâche approuvée de porter les bons paramètres sans les appliquer.
- **`attendu_recette` et `attendu_builder`**, exigées dès que la tâche reçoit une recette en paramètre : comparées aux paramètres de **chaque** `construire-image`.
- **Sans valeur attendue, refus**, sauf pour l'image hors déclaration nommée dans la règle : `builds/sample-app`.
- Une valeur attendue et aucune `construire-image` dans la provenance : refus.

**`porte.fermeture_plateforme`** : `attendu_fermeture=aucune` lève l'exigence, pour la voie image seulement, et seulement si la préparation a reçu `fermeture: aucune` et n'a rendu aucune fermeture. `attendu_fermeture` est obligatoire pour une image déclarée (`gomod` ou `aucune`).

**Déclaration** : forme neuve de recette, `{task, digest, file, sha256, builder}`, et `closures: []` admis avec elle seule. L'ancienne forme, `{task, digest}`, reste lue. Une montée de Go change donc la pipeline **et** la déclaration de chaque application.

## Prédictions

Règles (`ec opa eval`, provenances réelles de caddy et de `sample-app`, modifiées à la main pour les cas neufs ; `ec opa test` pour les tests) :

| N° | Cas | Attendu |
|---|---|---|
| R-1 | Les 39 tests existants de la porte, et les conditions retirées une à une par `bascule.sh regle` et `s4d2.sh regle` | 39 verts sans y toucher ; mêmes conditions couvertes qu'avant |
| R-1b | Provenance réelle d'un deb (07d), sans valeur attendue | Admise |
| R-2 | `sample-app`, sans valeur attendue | Admise |
| R-3 | caddy publié (`c2-caddy-2`), `attendu_tache` de sa déclaration, `gomod` | Admis |
| R-4 | caddy, sans valeur attendue | `porte.recette_declaree` |
| R-5 | Source de caddy construite par la tâche de `sample-app` (réserve 1 de la 21), `attendu_tache` de caddy | `porte.recette_declaree` ; admis aujourd'hui |
| R-6 | Tâche commune, bonnes recette et image de build | Admis |
| R-7 | Tâche commune : recette absente ; autre recette ; autre image de build ; deux `construire-image` dont une mauvaise ; tâche de `sample-app` portant les bons paramètres ; valeur attendue mal formée | `porte.recette_declaree` à chaque fois |
| R-8 | `aucune` déclarée et fermeture absente ; `aucune` déclarée et fermeture présente ; `gomod` déclaré et fermeture absente ; `aucune` pour `sample-app` ; `aucune` pour un deb | Admis ; refus ; refus ; refus ; refus |
| R-9 | Provenances de TaskRun seules | `porte.taches_vues` |
| R-10 | Chaque condition neuve retirée tour à tour | Au moins un test échoue |

Tâche :

| N° | Cas | Attendu |
|---|---|---|
| T-1 | Recette de caddy en paramètre, vrai script de la tâche | Image `df740531` ; la recette est lue dans la pipeline rendue en YAML, pas dans le fichier |
| T-2 | Texte de la recette modifié, empreinte inchangée | Refus avant construction |
| T-3 | `builder` différent de l'image reçue | Refus avant construction |
| T-4 | `racine-mo` : 2048 ; 8192 ; `4096; id` | Taille lue 2048 ; refus ; refus |
| T-5 | Sans fermeture, recettes d'essai en C (`gcc`), image `sbuild-debian13`, image finale vide : lien statique ; lien dynamique avec la glibc copiée de l'image de build | Construits ; chaque binaire s'exécute **dans la racine de son image**, pas dans celle de l'hôte |
| T-5b | Lien dynamique sans copier la glibc | Construit, mais ne démarre pas (témoin) |
| T-7 | `version` : `v2.11.9`, `9.2.2` ; `9.2`, `9.2.2 -X`, deux lignes | Acceptées ; refusées |
| T-6 | `preparer-entrees` avec `aucune` | Aucun résultat de fermeture, pas de dossier `deps` |

Ajouté le 31/12, après les premiers essais en C et avant de le lancer : **T-8**, même programme que « lien statique », sources montées au lieu d'être copiées, une seule étape. Attendu : même image (`2c053c4e`), et environ 2,1 Go de tmpfs au lieu de 3,5.

Ajouté le 31/12 après la relecture du bilan, avant de le lancer : **R-11**, `sample-app` construite par la tâche commune, sans valeur attendue. Voulu : `porte.recette_declaree`. Prédit avec la règle actuelle : **admise, à tort**, car l'exemption tient au seul nom de l'image. Avec des valeurs attendues justes : admise.

Ajouté le 31/12 après la seconde relecture, avant de le lancer : **R-12**, `sample-app` construite par la tâche de caddy, sans valeur attendue. Prédit : admise, avant comme après la règle ; c'est une limite connue, pas un résultat voulu.

**Point d'arrêt** : si R-5, R-7 ou T-1 échoue, le choix 2 est reposé au propriétaire.

**Ce que l'étape B ne prouvera pas** : le vrai `ec validate image` avec la politique entière, Kata, BuildKit v0.34.1 et Tekton. En particulier, une recette contenant `$(nproc)` ou `$(VERSION)` n'est jugée que là. Tout cela vient à l'étape D.

## Relecture

Plan relu par le conseiller après `0859c541`, corrigé avant tout code ; ces corrections ne sont pas relues. **Écarts** : la sonde `ec-donnee.sh` et l'essai de Grype ont été lancés avant d'être enregistrés dans git ; la sonde a signé une image vide avec une clé jetable, sur l'hôte.
