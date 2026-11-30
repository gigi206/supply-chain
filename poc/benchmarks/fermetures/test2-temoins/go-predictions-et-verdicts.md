# Témoin « app sur la source fournie par Nix » : prédictions avant passage (2026-11-30T20:23:03Z)

Accord du propriétaire : « Oui, installer » (cyclonedx-gomod).

Entrées :
- source : `/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source` (entrée `src` du flake de test2, arbre vérifié égal au commit 8fcaa7cd par run.sh) ;
- vendor : `/nix/store/jappyvkwgy1zm4p2g65bdjf3xfpyhd1x-traefik-3.0.0-nix-go-modules` (FOD de buildGo127Module, GOFLAGS `-mod=vendor -trimpath`, 414 modules dans modules.txt, 406 fichiers LICENSE*) ;
- outil : cyclonedx-gomod du nixpkgs du flake (9de57ddb), Go 1.27.4 du store ;
- dossier de travail sur disque : `~/.cache/supply-chain-argo-l3/test2-temoin` (liens vers le store, rien de copié du store) ;
- mêmes options que run.sh : `app -json -output-version 1.6 -main cmd/traefik -packages -std -licenses -assert-licenses`.

Témoin 1, vendor de Nix :
- V1 : l'outil s'installe depuis le cache binaire, sans construction.
- V2 : `app` aboutit sur un dossier sans `.git` (incertain : run.sh dit qu'il faut un vrai `.git` pour la version du module local).
- V3 : 0 empreinte (documentation amont, « Vendoring »).
- V4 : moins de licences que les 361 de test2 (documentation amont : la détection peut échouer).
- V5 : mêmes 366 modules que test2 (même main, même plateforme).
- V6 : arêtes : N, pas de prédiction (en mode vendor, Go n'a pas le graphe des go.mod).

Témoin 2, proxyVendor (flake séparé dans le dossier de travail, celui de test2 n'est pas touché) :
- X1 : la FOD télécharge les modules par le réseau ; une première passe avec `lib.fakeHash` donne l'empreinte.
- X2 : la sortie est un cache de téléchargement (`cache/download`) servi en `GOPROXY=file://`.
- X3 : `app` sur ce cache donne 366 empreintes égales à celles de test2 (h1 de go.sum), 361 licences et 2697 arêtes, comme test2.

## Résultat du témoin 1, puis additif avant le témoin 2 (2026-11-30T20:25:02Z)

- V1 tenue : cyclonedx-gomod-1.12.0 copié du cache binaire, aucune construction ; même binaire que celui de test2 (SHA-256 1f44b824…, égal à `metadata.tools` de app.cdx.json).
- V2 en partie : sans dépôt git, simple avertissement (version du module local non résolue).
- V3 à V5 non atteintes : `app` échoue (code 1) sur `go mod graph`, qui demande le go.mod de chaque dépendance (`cloud.google.com/go/auth` : module lookup disabled by GOPROXY=off). Aucun SBOM écrit. `go list -deps`, lui, voit 368 modules dans le vendor.
- V6 : échec, voir ci-dessus.

Additif pour le témoin 2, binaire construit par Nix avec proxyVendor (même source, même interface web `5y4fk35m…`, mêmes ldflags) :
- X4 : `go version -m` montre un h1 par module.
- X5 : aucun `vcs.*` (source sans dépôt git) : le check.js de test2 le refuserait.
- X6 : `cyclonedx-gomod bin` sur ce binaire donne des empreintes égales à celles de `app`.

## Résultats partiels du témoin 2, puis additif (2026-11-30T20:32:37Z)

- X1 tenue : passe 1 en échec voulu, empreinte `sha256-s0ddUKs2C0OI/ZLJzRQly5zmZvcNrGNMcxUcKsXsvg4=` ; passe 2 aboutie.
- X2 en partie : la sortie a la forme de `cache/download` à sa racine (374 Mo, 1501 `.mod`, 410 `.zip`, 410 `.ziphash`), servie en `GOPROXY=file://`.
- X4 en partie : 367 lignes `dep`, 364 avec un h1. Les 3 autres sont des modules remplacés, dont le h1 est sur la ligne `=>` (2) ou absent (module local).
- X5 tenue : aucune ligne `vcs`.
- X3 non atteinte : `app` échoue (code 1) : « failed to determine version of main module: no git repository found ». L'outil n'a pas d'option pour donner cette version (aide de `app`). go.mod et go.sum de la copie inchangés.
- X6 : `bin` aboutit (code 0), 366 empreintes sur 367 composants, 0 licence (« module not in cache »), comme le `bin` de test2. Comparaison des empreintes faite avec X3'.

Additif : X3', `app` sur une copie de la source de Nix à laquelle est ajouté le `.git` du clone de test2 (14 Mo, HEAD sur `master`, commit 8fcaa7cd dont l'arbre est égal à la source de Nix d'après run.sh). Le cache `proxyVendor` est la seule source de modules, avec un cache de modules neuf et le réseau coupé (`unshare -rn`).
- X3'a : `app` aboutit.
- X3'b : composants, empreintes et licences identiques à ceux de test2 (366 empreintes, 361 licences).
- X3'c : 2697 arêtes, identiques à celles de test2.
- X3'd : `bin` du binaire Nix contre `app` : mêmes modules, mêmes empreintes.

## Verdicts de X3' et compléments (2026-11-30T20:35:44Z)

- La copie : HEAD 8fcaa7cd, 0 fichier suivi modifié, 0 non suivi. go.mod et go.sum inchangés après passage.
- **Écart de protocole** : le cache de modules n'était pas neuf. Le `rm -rf` a échoué sur les fichiers en lecture seule du cache rempli par la tentative X3. Ce cache venait lui aussi du seul `GOPROXY=file://` de Nix, réseau coupé.
- X3'a tenue : `app` code 0. Seuls avertissements : 5 modules sans licence détectée.
- X3'b tenue : 368 composants sur 368 identiques à test2 (nom@version, empreinte, licence), soit 367 empreintes et 361 licences.
- X3'c tenue : 2697 arêtes sur 2697 identiques, 115 directes.
- X3'd tenue au sens de test2 : 366 modules identiques, empreinte comprise. Restent seulement le module local (`./pkg/config/dynamic/ext@(devel)` sans empreinte côté `bin`) et `std` (côté `app`), comme dans le contrôle de test2.
- X6 tenue : le `bin` du binaire Nix est égal au `bin` de test2 sur 367 lignes (module, empreinte). Composant principal du `bin` Nix : version nulle, faute de `vcs`.
- Complément : les 410 `.zip` du cache `proxyVendor` sont exactement les 410 modules externes de Hermeto. Les 2 autres de Hermeto sont le module principal et le module local.
- Nettoyage : copies de source et caches effacés (2,1 Go). Gardés : `sorties/` (2,4 Mo) et `proxyvendor.nix`. Restent dans le store Nix : cyclonedx-gomod 1.12.0 (20 Mo), le cache `proxyVendor` (374 Mo) et le binaire (216 Mo).

## Additif sur relecture du conseiller : mod -test, bin du binaire vendor, .ziphash, test2 intact (2026-11-30T20:37:54Z)

Même montage que X3' : copie neuve avec le `.git` du clone de test2, cache `proxyVendor` de Nix seule source, cache de modules neuf (rendu inscriptible avant effacement), réseau coupé.
- M1 : `mod -test -licenses -assert-licenses -std` aboutit. Incertain : s'il passe par `go list -m all`, les 492 modules jamais téléchargés le font échouer.
- M2 : ses modules sont les 410 du cache de Nix (mêmes noms et versions), plus le module local.
- M3 : empreinte sur chaque module externe, licence sur la plupart, plus de 2697 arêtes.
- B1 : `bin` sur le binaire de Nix en mode vendor (`f6816053…`) : 0 empreinte et version nulle.
- Z1 : les `.ziphash` des 410 modules sont égaux entre le cache de Nix et celui de Hermeto.
- I1 : aucun fichier de /home/gigi/test2 modifié depuis le début de cette lecture (19:57Z).

## Verdicts de l'additif (2026-11-30T20:39:52Z)

- M1 démentie : `mod -test` échoue (code 1). Il lance `go list -mod readonly -json -m all`, qui demande les 904 modules de la liste de construction, dont 492 absents de tout cache, celui de Nix comme celui de Hermeto. Copie : HEAD 8fcaa7cd, 0 fichier suivi modifié, cache de modules neuf (0 fichier au départ), go.mod et go.sum inchangés.
- M2, M3 non atteintes.
- B1 tenue : `bin` sur `f6816053…` donne 367 composants, 0 empreinte et une version principale nulle.
- Z1 tenue, et au-delà : 410 `.ziphash` égaux, et 410 `.zip` égaux octet pour octet entre le cache de Nix et celui de Hermeto.
- I1 tenue : 0 fichier de test2 modifié depuis 19:57Z (`find -newermt`, hors `.bazel-cache`).
- Nettoyage refait ; restent `sorties/` (2,8 Mo) et `proxyvendor.nix`.
