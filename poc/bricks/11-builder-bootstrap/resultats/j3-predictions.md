# Brique 11, J3 : reproduire les 12 binaires officiels de Triggers v0.37.2 et Pipelines v1.15.5 (prédictions, écrites avant le passage)

Choix du propriétaire : « Triggers et Pipelines », réponse reçue à 2026-12-03T15:22:13Z à la question « Quelle suite pour la brique 11 ? ». L'option disait que deux clones depuis github.com demanderaient un accord : il est demandé à part.

Méthode : celle de J2, qui a reproduit Chains au bit près. Script : [`j3-tekton.sh`](../j3-tekton.sh).

## Étape `officiel` : faite avant l'accord (hôte seul, 15:23:17Z à 15:23:24Z)

Journaux : [`j3-officiel-passage1.log`](j3-officiel-passage1.log), puis [`j3-officiel.log`](j3-officiel.log) (15:27:46Z, même lecture, plus le compte des couches). Douze manifestes et leurs couches sont lus dans le cache OCI local du miroir de la 08, tous conformes à leur digest. Un binaire `/ko-app/*` est extrait par image. Les buildinfo sont gardés sous `~/.cache/supply-chain-poc/11/j3`.

- **Pipelines** (8 binaires) : go1.27.3, `vcs.revision=7c7d6de97aae…`.
- **Triggers** (4 binaires) : go1.27.1, `vcs.revision=799a5fbb9c58…`, `DefaultGODEBUG` déduit par Go.
- **Les 12** : `-trimpath=true`, `CGO_ENABLED=0`, `GOAMD64=v1`, **`vcs.modified=false`**, **aucun `-ldflags`**, modules embarqués (aucune somme `h1:`, inventaire).

## Ce que le passage touchera

| Étape | Touche | Accord |
|---|---|---|
| `sources` | **Réseau** : `git clone --depth 1 --single-branch --branch <étiquette>` de `https://github.com/tektoncd/triggers.git` (v0.37.2) et `https://github.com/tektoncd/pipeline.git` (v1.15.5), sous `~/.cache/supply-chain-poc/11/j3`. Taille non connue d'avance, modules embarqués compris ; elle sera relevée | **nommé, à demander** |
| `construire` | Hôte seul, hors réseau (`unshare --net`) : go1.27.3 et go1.27.1, déjà locaux | compris dans le même accord |
| `comparer` | Hôte seul | idem |

## Prédictions

| # | Prédiction |
|---|---|
| R1 | Les deux clones aboutissent. Leur tête est égale au commit de l'étiquette relevé en J1 (`799a5fbb9c58`, `7c7d6de97aae`) et au `vcs.revision` complet des binaires officiels. Arbres propres |
| R2 | Les 12 constructions aboutissent hors réseau, sans réglage « NON APPLIQUÉ » |
| R3 | **Les 12 binaires reconstruits sont identiques au bit près à l'officiel**, buildinfo complets égaux (confiance moyenne à haute, au vu de Chains) |
| R4 | ~~Risque : un clone de **profondeur 1**~~. **Levé avant l'accord** par un banc hors réseau ([`j3-banc-profondeur.sh`](../j3-banc-profondeur.sh), [journal](j3-banc-profondeur.log), 15:26:50Z) : copie locale de la source de Chains, étiquette posée sur la copie, clone `file://` aux options exactes de `sources`, go1.27.1. Résultat : `v0.29.9+dirty`, même `vcs.time`, **sha256 `c564579f…`** |
| R5 | L'étape `sources` part sans configuration git de l'hôte : ni globale, ni système, ni locale, car elle est lancée hors de tout dépôt. Pas d'assistant d'identifiants, pas d'invite, pas de réécriture d'adresse. Configuration effective contrôlée vide avant le clone. Commit contrôlé sur 40 caractères contre `vcs.revision` dès `sources`. Étiquette : type d'objet et blocs de signature comptés, signature non vérifiée, faute de clé épinglée |

## Écarts et compléments de la préparation (après relecture du conseiller, qui a eu lieu après le commit `dbcfd04f`)

- `officiel` a tourné sur l'hôte avant l'accord, comme l'inventaire : lecture du cache local seulement.
- Le banc de profondeur ajoute une compilation sur l'hôte, hors réseau. Son cache est effacé.
- L'effacement d'un clone précédent par un chemin en variable est retiré : un clone déjà présent arrête `sources` en « NON JUGÉ ».
- **Couches autres que la dernière, distinctes sur les 12 images : 6** (`250c06f7c38e`, `279f4cbabb93`, `32f85ef326f5`, `b8cbc0e1d306`, `bf5998ea3644`, `fe07684b16b8`). `bf5998ea3644` est aussi la première couche de Chains. Ce sont les images de base, non traitées par J3.

## Passage (« Lance J3 », réponse du propriétaire à 2026-12-03T15:29:28Z) : **12 binaires sur 12 identiques au bit près**

D'un trait, de 15:29:34Z à 15:31:32Z. Journaux : [officiel](j3-officiel.log), [sources](j3-sources.log), [construire](j3-construire.log), [comparer](j3-comparer.log). Les deux lectures précédentes d'`officiel` sont archivées (`-passage1`, `-passage2`).

| # | Résultat |
|---|---|
| R1 | **Tenue**. Les deux clones aboutissent en 10 s : triggers 133 Mo (vendor 109 Mo), pipeline 141 Mo (vendor 105 Mo), un commit chacun. Têtes égales au commit de J1 et au `vcs.revision` complet des officiels. Arbres propres |
| R2 | **Tenue** : 12 constructions hors réseau, en go1.27.3 et go1.27.1, de 15:29:52Z à 15:31:31Z. Aucun réglage « NON APPLIQUÉ » |
| R3 | **Tenue** : `bilan : 12 binaires identiques au bit près sur 12`, buildinfo complets égaux pour chacun |
| R4 | Levée avant le passage (banc de profondeur) ; confirmée par R3 |
| R5 | **Tenue** : configuration git effective vide avant le clone. Les étiquettes `v0.37.2` et `v1.15.5` sont des étiquettes **légères** (objet `commit`), sans bloc de signature : il n'y a pas de signature d'étiquette à vérifier |
