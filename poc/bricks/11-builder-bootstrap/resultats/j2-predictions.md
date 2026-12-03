# Brique 11, J2 : reproduire le binaire officiel du contrôleur de Chains v0.29.9 (prédictions, écrites avant le passage)

Cible choisie : « Chains v0.29.9 », réponse du propriétaire à 2026-12-03T14:33:27Z, sur la question « Par quelle cible commence la reconstruction ? ». Ce choix ne vaut que la préparation à sec. Le passage attend un accord nommé.

Méthode, celle du précédent Kyverno (08, [`kyverno-correctif-c-reproduction.log`](../../08-trust-plane/resultats/kyverno-correctif-c-reproduction.log)) :

1. Lire le binaire officiel dans l'image en service.
2. Reconstruire au tag, hors réseau.
3. Comparer.

Ni ko, ni image, ni signature, ni mise en service. Script : [`j2-chains.sh`](../j2-chains.sh).

## Ce que le passage touche

| Étape | Touche | Accord |
|---|---|---|
| `officiel` | **Lecture anonyme du vrai Zot** (`192.168.161.13:5000`) : manifeste amd64 `2200972d…` de `amont/tektoncd/chains/…/cmd/controller` et ses couches (3 d'après la 19). Aucune écriture. Fichiers copiés sous `~/.cache/supply-chain-poc/11/j2` | **nommé, à demander** |
| `construire` | Hôte seul, dans un espace de noms réseau vide (`unshare --net`) : clone local du clone de la 08 (`src29`), Go de mise | compris dans le même accord |
| `comparer` | Hôte seul | idem |

## Bancs à sec (faits, sans lire Zot)

| Banc | Buildinfo d'entrée | Résultat |
|---|---|---|
| [1](j2-banc-a-sec-1.log) (14:35:33Z) | Fictif : go1.26.10, `-trimpath=true`, `CGO_ENABLED=0`, `vcs=git`, sans `-ldflags` | Construit hors réseau en 50 s ; sha256 `8bc86a27…` ; 306 modules `dep` ; `mod` en pseudo-version `v0.0.0-20261022071925-89219ea5443f` ; `vcs.modified=false` |
| [2](j2-banc-a-sec-2.log) | Le même, avec `mod … v0.29.9` | Étiquette locale `v0.29.9` posée sur le commit, mais **même sha256 et même pseudo-version** : l'étiquette locale ne change pas la version inscrite. Cause non établie |

## Prédictions

| # | Prédiction | Ce qui la tranche |
|---|---|---|
| Q1 | Le manifeste lu a le digest `2200972d…`. Une seule couche porte `ko-app/controller` | `j2-officiel.log` |
| Q2 | Le binaire officiel est construit en **go1.26.10** (lecture de la 19), avec `-trimpath=true` et `CGO_ENABLED=0` | `j2-officiel-buildinfo.txt` |
| Q3 | La construction aboutit hors réseau, avec le Go lu en Q2, présent parmi les toolchains de mise | `j2-construire.log` |
| Q4 | **Le binaire reconstruit est identique au bit près à l'officiel.** Prédiction tenue avec une confiance moyenne. Risques connus : la ligne `mod` (bancs 1 et 2), les `-ldflags` de la release, et les champs `vcs.*`, si la release n'a pas été construite depuis une copie git propre | `j2-comparer.log` |
| Q5 | En cas d'écart, il porte sur les lignes du buildinfo (version du module, `-ldflags`, `vcs.*`), et la liste des modules `dep` est identique | `j2-comparer.log` |
