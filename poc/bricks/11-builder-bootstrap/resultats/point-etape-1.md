# Brique 11 : point d'étape n° 1 (à sec)

Choix du propriétaire : « Point d'étape à sec », verbatim, réponse reçue à 2026-12-03T16:19:02Z à la question « Quelle suite pour la brique 11 ? ». Point écrit sans téléchargement, sans VM ni cluster. Il ne s'appuie que sur les journaux archivés de la 11 et sur les README des briques citées.

**Temps de la 11** : 3 h 5 min 11 s, de l'ouverture (13:14:19Z) à 16:19:30Z, en temps écoulé. Estimation : 1,5 pw ; seuil de la règle des 2× : 3 pw.

## Le seuil, clause par clause

Seuil (README racine, ligne 133) : « Toolchain Go StageX reproduite ; images mock et sbuild reconstruites ; images Tekton, Conforma et Zot reconstruites depuis les sources ».

| Clause | État | Mesure | Ce qui manque ou bloque |
|---|---|---|---|
| **Toolchain Go StageX reproduite** | **Non mesurée** | J1 : StageX actif, Go 1.27.4 à l'étiquette 2026.11.1 (sans entrée de signature sur `main` au 03/12), 3 fichiers de signature pour l'image Go des trois étiquettes précédentes. StageX est « À surveiller, hors chemin critique » au doc 04 | Le seuil le mettrait sur le chemin critique : décision du propriétaire (point 3). Les binaires officiels de Tekton et de Zot sont construits avec **Go amont** (go1.27.1, go1.27.3), pas avec StageX |
| **Images mock reconstruites** | **Mesurée par la 05** (pas par la 11) | `mock-rocky9@70f8c412…` et `rocky9-bootstrap@6de899ac…` : construites par la pipeline, publiées deux fois au même digest, provenance signée par Chains ([README de la 05](../../05-rpm-mock/README.md), ligne 545) | Elles partent de l'amorce `rockylinux:9.8`, copiée par digest et non signée. Rien n'est reconstruit depuis une graine |
| **Images sbuild reconstruites** | **Mesurée par la 06 et la 07d** (pas par la 11) | `sbuild-debian13@749d746c…` : construite par la plateforme **sans réseau**, deux exécutions au même digest, racine produite par mmdebstrap depuis l'instantané Debian signé ([README de la 06](../../06-deb-sbuild/README.md), lignes 980 et 996). Variante avec Go amont `627a3614…`, signée par Chains ([README de la 07d](../../07d-deb-go126/README.md), ligne 415) | Amorce `debian:trixie-20261104-slim` par digest, non signée. Laquelle des deux images est en service n'est pas relu le 03/12 |
| **Images Tekton reconstruites depuis les sources** | **Binaires : mesurés. Images : non** | J2 et J3 : **le binaire `ko-app/*` de chacune des 13 images** (Chains, 8 de Pipelines, 4 de Triggers) est reconstruit hors réseau depuis l'étiquette, **identique au bit près**, avec des buildinfo égaux. Chains est construit deux fois au même sha256 | Non reconstruites : 3 couches de base (`static-base` dans 12 images ; `tini-git` en deux couches pour `resolvers`), 4 couches de données de ko (`var/run`) et l'image busybox. Aucune image n'est assemblée, signée ni mise en service |
| **Conforma reconstruit** | **Non traitée** | Lecture locale du binaire `ec` v0.10.42 : go1.26.7, pseudo-version (la construction ne voyait pas encore l'étiquette v0.10.42), 347 modules hors vendor, strippé | Point 5 ouvert : la porte reste hors de cette brique. Coût annoncé : go1.26.7, clone avec historique, modules |
| **Zot reconstruit depuis les sources** | **Binaire : mesuré** | J4 : `zot-linux-amd64` v2.1.22 (sha256 `33b9b5bf…`, épinglée par la 08, relevée sur `sc-stockage` le 05/11) reconstruit hors réseau, **identique au bit près**, buildinfo égaux ; `zui.tgz` embarqué retrouvé fichier par fichier dans l'officiel | Une seule construction. Zot tourne en binaire, pas en image (point 4). Provenance de `zui.tgz` au-delà de GitHub non établie |

**Action du doc 04 (§5, ligne 196)** : « reconstruire […] puis les signer avec notre clé et inscrire leur provenance ». **La signature et la provenance ne sont pas faites.** Ce qui passe par la pipeline est bloqué tant que Zot est injoignable depuis l'hôte (passage 1 de J2, « no route to host », cause non établie).

## Points ouverts du cadrage, avec ce qui est mesuré

1. **Ce que « reconstruite » doit prouver.**
   - *Identique à l'amont* : **mesuré** pour 14 binaires (Chains, Pipelines, Triggers, Zot).
   - *Reproductible chez nous* : mesuré pour Chains (deux constructions indépendantes) et, par la 05 et la 06, pour les images mock et sbuild. Pour Pipelines, Triggers et Zot, une seule construction.
   - *Construite par la pipeline signée, avec provenance* : mesuré seulement pour les images mock et sbuild (05, 06, 07d). Rien pour Tekton ni Zot, et bloqué pendant que Zot est injoignable.
2. **Où s'arrête la reconstruction.** Le binaire est fait. Restent les couches de base (3, déclarées par annotation dans chaque manifeste), les données de ko (4) et busybox. Les amorces de mock et de sbuild ne sont pas reconstruites.
3. **Le Go de départ.** *Lecture de la session* : sous la lecture « identique à l'amont », l'amont impose le Go de chaque binaire (go1.27.1 pour Chains, Triggers et Zot, go1.27.3 pour Pipelines, go1.26.7 pour `ec`), tous de Go amont. Le choix entre StageX, Go amont et le Go de hex0 (branche Nix, go1.26.10 au jalon B7) ne reste ouvert que sous les deux autres lectures. La provenance des modules `golang.org/toolchain` employés s'arrête à proxy.golang.org et sum.golang.org (pas de `.asc`).
4. **Zot : binaire ou image.** Zot tourne en binaire sous systemd. Le binaire est reproduit. *Lecture de la session* : c'est toute la clause pour Zot sous la lecture « identique à l'amont ». Non tranché.
5. **Conforma** : non traité.
6. **Renvois hérités** (Node dans l'image de build, entrées de l'image de build archivées par digest, Alertmanager) : aucun n'est traité par la 11.
7. **Mise en service** : rien n'est mis en service, ni remplacé.

## Ce que la 11 a coûté en accès extérieurs (tous sur accord nommé)

| Accord | Ce qui est sorti |
|---|---|
| « Lance J1 » | Lectures d'API : api.securityscorecards.dev, api.github.com, codeberg.org |
| « Lance le passage 3 » | go1.27.1 (module `golang.org/toolchain`, proxy.golang.org et sum.golang.org) |
| « Lance J3 » | Clones de `tektoncd/triggers` v0.37.2 et `tektoncd/pipeline` v1.15.5 (profondeur 1, anonymes) |
| « Lance J4 » | Clone de `project-zot/zot` v2.1.22 ; 473 modules, puis le graphe entier (565 modules, 4,1 Go) |
| « Lance la suite de J4 » | `zui.tgz` (`commit-8e8457d`, via release-assets.githubusercontent.com) |

Les caches des bancs (j2 deux fois, j3, j4 : 16,6 Go au total) sont effacés. Seul le cache des réponses de J1 reste, dans `~/.cache/supply-chain-poc/11/j1`.
