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
| [3](j2-banc-a-sec-3.log) (14:43:22Z, après relecture du conseiller) | Fictif : `mod … v0.29.9+dirty`, `vcs.modified=true`, `-tags=essai` | Arbre rendu « sale » par un fichier non suivi vide : `vcs.modified=true` et suffixe `+dirty` reproduits ; version toujours en pseudo-version ; `-tags=essai` signalé « NON APPLIQUÉ » ; sha256 `5b46ea3d…` |

Le passage 3 suit la relecture du conseiller, qui a eu lieu **après** le commit `b582e709` :

- lecture rendue anonyme par une configuration docker vide ;
- nom du membre `ko-app/controller` toléré avec `./` ou `/` en tête (éprouvé sur deux couches fabriquées en local) ;
- restes des passages effacés en tête d'étape ;
- arbre « sale » traité, `GOAMD64` appliqué, réglages non appliqués listés.

Les caches des bancs (1,8 Go de cache de compilation) sont effacés : le passage repartira de zéro.

**Écart à signaler** : la préparation annoncée était « prédictions et script ». Les bancs ont aussi **compilé trois fois le contrôleur sur l'hôte**, en local et hors réseau, sans rien installer.

## Prédictions

| # | Prédiction | Ce qui la tranche |
|---|---|---|
| Q1 | Le manifeste lu a le digest `2200972d…`. Une seule couche porte `ko-app/controller`. Aucune sha256 du binaire officiel n'est archivée dans la 08 ni dans la 19 : `48b2a801…`, dans le journal de la 19, est le binaire de l'essai modifié. La valeur attendue n'est donc pas épinglée | `j2-officiel.log` |
| Q2 | Le binaire officiel est construit en **go1.26.10** (lecture de la 19), avec `-trimpath=true` et `CGO_ENABLED=0` | `j2-officiel-buildinfo.txt` |
| Q3 | La construction aboutit hors réseau, avec le Go lu en Q2, présent parmi les toolchains de mise | `j2-construire.log` |
| Q4 | **Le binaire reconstruit est identique au bit près à l'officiel.** Prédiction tenue avec une confiance moyenne. Risques connus : la ligne `mod` (bancs 1 à 3 : une étiquette locale ne change pas la pseudo-version ; si l'officiel porte `v0.29.9`, le premier test, local, sera de vérifier que git voit l'étiquette dans l'espace de noms de la construction), les `-ldflags` de la release, un réglage non appliqué | `j2-comparer.log` |
| Q5 | En cas d'écart, il porte sur les lignes du buildinfo (version du module, `-ldflags`, `vcs.*`), et la liste des modules `dep` est identique | `j2-comparer.log` |
| Q6 | Si `sc-stockage` est arrêtée ou si Zot refuse la lecture anonyme, `officiel` s'arrête en « NON JUGÉ » : la VM n'est pas démarrée et aucun identifiant n'est employé | `j2-officiel.log` |

## Passage 1 (« Lance J2 », réponse du propriétaire à 2026-12-03T15:02:16Z) : non jugé

De 15:02:21Z à 15:02:25Z ([officiel](j2-officiel-passage1.log), [construire](j2-construire-passage1.log), [comparer](j2-comparer-passage1.log)).

- `crane manifest` échoue sur `192.168.161.13:5000` : « no route to host », avec une tentative en https puis une en http. **La connexion a échoué : aucune requête n'a été émise.** Une tentative en http ne réduirait pas la mesure, puisque le manifeste et les couches sont contrôlés à leur digest, sans identifiants.
- **Q6 tenue** : arrêt en « NON JUGÉ », sans identifiant, sans démarrer de VM et sans rien tenter d'autre. `construire` et `comparer` s'arrêtent aussi en « NON JUGÉ ».
- **Q1 à Q5 : non jugées.**
- **Cause non établie.** L'état des VM n'est pas lu : c'est une action sur les VM, soumise à l'accord du propriétaire. Les interfaces de l'hôte, lues sans toucher aux VM, montrent `virbr-scpoc` actif (192.168.161.1/24) avec trois interfaces `vnet` : ce n'est pas une preuve que les VM tournent.

## Passage 2, écrit avant de le lancer : même image, lue dans le cache OCI local du miroir de la 08

Le miroir de la 08 (`08/commun.sh`, fonction `miroir`) copie chaque image amont par digest dans un cache OCI local de l'hôte (`~/.cache/supply-chain-poc/08/telechargements/oci/<dépôt>`), puis de ce cache vers Zot. Les octets poussés dans Zot sont ceux de ce cache.

Contrôles faits en local, le 03/12, avant le passage :

- le manifeste `2200972d…` y est présent, et sa sha256 est égale au digest du tsv de la 08 ;
- ses trois couches sont présentes, et leurs préfixes sont ceux relevés par la 19 (`bf5998ea3644`, `deef28583639`, `7d13a28e25a6`).

**Écart de méthode** : l'étape `officiel` lit **l'image au digest en service**, depuis la copie locale du miroir, et non dans le service. Tout se joue sur l'hôte, sans réseau ni VM : l'accord « Lance J2 » couvrait une lecture de Zot, plus large que celle-ci. Le script prend `SOURCE=layout`, garde les contrôles par digest et ajoute celui des préfixes de la 19.

Les prédictions Q1 à Q5 restent celles écrites plus haut. Q1 s'ajoute ce contrôle : couches égales aux préfixes de la 19. Q6 ne s'applique pas (pas de Zot).

## Passage 2 (SOURCE=layout, 15:07:17Z à 15:07:18Z) : officiel lu, construction non jugée

« Image au digest en service » veut dire ici : au digest épinglé par la 08 (tsv du 29/10). Le cluster n'est pas relu le 03/12.

Journaux : [officiel](j2-officiel-passage2.log), [construire](j2-construire-passage2.log), [comparer](j2-comparer-passage2.log) ; buildinfo : [`j2-officiel-buildinfo.txt`](j2-officiel-buildinfo.txt).

| # | Résultat |
|---|---|
| Q1 | **Tenue** : manifeste `2200972d…` conforme, couches égales aux préfixes de la 19, digests conformes. Une seule couche, la 3e (`7d13a28e25a6…`), porte le binaire, écrit **`/ko-app/controller`** avec un `/` en tête, ce que le filtre retouché après relecture tolère. Mode `-r-xr-xr-x`, `0/0`. sha256 officiel : **`c564579fcb687a3daeeca8359fdaaf9d766c435acd96ab5b8f9f4b857ba4d85a`** |
| Q2 | **Fausse** : construit en **go1.27.1**, pas en 1.26.10 (la lecture de la 19 était inexacte ; additif daté dans son README). `-trimpath=true` et `CGO_ENABLED=0` tenus. Aussi : `mod … v0.29.9+dirty`, `vcs.modified=true`, `vcs.revision=89219ea5…`, `DefaultGODEBUG=tracebacklabels=0,x509sslcertoverrideplatform=0`, 306 modules `dep` sans somme `h1:` (mode vendor) |
| Q3 | **Non jugée** : go1.27.1 absent des toolchains locales (1.26.9, 1.26.10, 1.26.11, 1.27.3) ; arrêt en « NON JUGÉ », sans téléchargement |
| Q4, Q5 | **Non jugées** |

**Diagnostic local** ([`j2-diagnostic.sh`](../j2-diagnostic.sh), [journal](j2-diagnostic.log), 15:07:50Z, hors réseau, avec go1.27.3 déjà local). Le même arbre (étiquette locale `v0.29.9`, un fichier non suivi) donne `v0.29.9+dirty`, `vcs.modified=true` et le même `DefaultGODEBUG` que l'officiel.

- Sur le même arbre, **go1.27.3** inscrit la version de l'étiquette en mode vendor, alors que **go1.26.10** inscrivait une pseudo-version (bancs 1 à 3). Ce n'est pas l'étiquette qui manquait. Que go1.27.1 se comporte comme go1.27.3 est une prédiction du passage 3. Le mécanisme n'est pas lu dans les sources de Go. Écart : cette quatrième compilation sur l'hôte n'était pas annoncée.
- Dans le même espace de noms, git voit l'étiquette (`git tag --points-at HEAD`, `git describe --exact-match`).
- Le binaire du diagnostic n'est pas comparé (Go différent) et il est effacé.

**Pour juger Q3 à Q5** : il faut go1.27.1. Une tâche `outils:go-1.27.1` est préparée dans `mise.toml`, sur le modèle de `outils:go-1.27` : module `golang.org/toolchain` tiré de `proxy.golang.org` et vérifié par `sum.golang.org`. **Elle n'est pas lancée** : ce téléchargement demande un accord nommé.

## Passage 3, prédictions écrites avant l'accord : go1.27.1, puis construire et comparer

**Lancement** :

1. `mise run outils:go-1.27.1` ;
2. `SOURCE=layout mise exec -- poc/bricks/11-builder-bootstrap/j2-chains.sh officiel construire comparer`. Les trois étapes sont relancées depuis le cache local : avec la source par défaut, `officiel` retenterait Zot.

**Téléchargement** :

- Module `golang.org/toolchain@v0.0.1-go1.27.1.linux-amd64`, environ 70 Mo, rangé dans le cache de mise (`~/.cache/supply-chain-poc/outils/gomodcache`).
- Pris sur `proxy.golang.org` et vérifié par `sum.golang.org`. C'est le niveau de vérification des tâches `outils:go-*` existantes : sans `.asc`, contrairement à l'archive de Go amont de la 07d.
- Hôtes : ceux que fixe la configuration (`GOPROXY`, `GOSUMDB`). Aucun journal réseau d'une tâche précédente ne confirme qu'il n'y en a pas d'autre : c'est une limite.
- L'empreinte du module (`ziphash`) est archivée par `construire`.
- En cas d'échec, arrêt, sans autre source.
- L'exécutable ne sert qu'à la comparaison, hors réseau. Rien n'est mis en service.

| # | Prédiction |
|---|---|
| Q3' | Le module se télécharge et se vérifie. La construction aboutit hors réseau en go1.27.1. « NON APPLIQUÉS » : aucun (`DefaultGODEBUG`, déduit par Go, est annoté à part) |
| Q4' | **Buildinfo reconstruit égal à l'officiel**, ligne à ligne : `go1.27.1`, `v0.29.9+dirty`, `vcs.*`, `DefaultGODEBUG`, 306 `dep`. **sha256 égal à `c564579f…`** (confiance moyenne) |
| Q5' | Si les buildinfo sont égaux et les sha256 différents, premier suspect : **ce qui a modifié l'arbre à la release**. Le fichier vide reproduit le drapeau `vcs.modified`, pas une source modifiée. Un fichier non suivi hors des paquets compilés n'entre pas dans le binaire ; une source modifiée, si |

## Passage 3 (« Lance le passage 3 », réponse du propriétaire à 2026-12-03T15:13:40Z) : **binaire identique au bit près**

1. **go1.27.1** ([journal](j2-go1271.log), 15:13:48Z à 15:14:03Z). `mise run outils:go-1.27.1` télécharge le module, `go: downloading go1.27.1 (linux/amd64)`, code 0. Zip de 75 704 807 octets ; `ziphash` `h1:MeqkXdYlyiVdqJXENOTyX7xd8QjDM/mxR52RKOFBS0M=`, vérifié par sum.golang.org au téléchargement.
2. **Passage 3 proprement dit** (15:14:06Z à 15:15:05Z) :
   - `officiel` : **NON JUGÉ**, à cause d'un bug du script ([journal](j2-officiel-passage3.log)). `cp` gardait le mode en lecture seule des blobs OCI : la copie du passage 2 ne pouvait pas être réécrite, et le binaire officiel venait d'être effacé en tête d'étape.
   - `construire` : fait ([journal](j2-construire-passage3.log)). go1.27.1, aucun réglage non appliqué, construit hors réseau en 59 s, sha256 `c564579f…`.
   - `comparer` : non jugé, faute du binaire officiel ([journal](j2-comparer-passage3.log)).
3. **Reprise** de `officiel` et `comparer` après correction (écriture par redirection, copies précédentes effacées ; `construire` non rejoué ; 15:15:26Z à 15:15:28Z).
   - `officiel` ([journal](j2-officiel.log)) : mêmes contrôles qu'au passage 2, sha256 `c564579f…`, buildinfo identique à celui du passage 2 ([copie](j2-officiel-buildinfo-passage2.txt)).
   - `comparer` ([journal](j2-comparer.log)) : **`OK   binaire reconstruit identique au bit près à l'officiel`**. sha256 `c564579fcb687a3daeeca8359fdaaf9d766c435acd96ab5b8f9f4b857ba4d85a` des deux côtés, 165 125 385 octets. Buildinfo complets égaux, avec les 306 `dep`, contrôle ajouté au journal.

| # | Résultat |
|---|---|
| Q3' | **Tenue** : module téléchargé et vérifié, construction hors réseau en go1.27.1, aucun réglage non appliqué |
| Q4' | **Tenue** : buildinfo égaux ligne à ligne (`go1.27.1`, `v0.29.9+dirty`, `vcs.*`, `DefaultGODEBUG`, 306 `dep`) et **sha256 égal à `c564579f…`** |
| Q5' | Sans objet. L'arbre « sale » de la release ne laisse aucune trace dans le binaire au-delà du drapeau : un fichier non suivi vide suffit à le reproduire |

**Q1 à Q5 initiales** : Q1 tenue (passage 2) ; Q2 fausse (go1.27.1, pas 1.26.10) ; Q3 et Q4 tenues sous leur forme Q3' et Q4' ; Q5 sans objet ; Q6 tenue (passage 1).

## Passage 4 : rejeu d'un trait, après relecture du conseiller

15:19:06Z à 15:19:56Z, `SOURCE=layout`, cache de compilation vidé. Égalité des buildinfo complets dans le script. Résultat : `OK   buildinfo complets égaux, dep compris` et `OK   binaire reconstruit identique au bit près à l'officiel` (`c564579f…`). C'est une seconde construction indépendante à la même sha256.

Les journaux du passage 3 sont archivés : `-passage3` pour la première partie, `-passage3-reprise` pour la reprise, et `j2-reconstruit-buildinfo-passage3.txt`.
