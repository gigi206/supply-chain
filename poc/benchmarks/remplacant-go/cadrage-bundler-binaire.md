# bundler : téléchargement par un binaire d'origine, cadrage et prédictions, à sec

Écrit le 2026-12-11, après la décision du propriétaire « bundler à sec (Reco.) » (relevé `date -u` juste après la réponse :
2026-12-11T12:55:35Z). Il précède les mesures et tout code.

**Lancements déjà faits, hors isolement** : entre 12:52:38Z et 12:55:35Z, pour relever l'hôte avant la question, trois
commandes ont été lancées sous le vrai `HOME` : `gem list bundler`, `ruby -e 'require "bundler"'` et `bundle3.3 --version`.
Relevé à 13:00:51Z : `~/.gem` n'existe pas, et `~/.bundle` (2026-09-22), `~/.cache/gem` (2026-04-23) et `~/.local/share/gem`
(2024-05-28) n'ont aucun fichier plus récent que 12:50:00Z. Aucune trace n'est donc relevée.

- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md). Chapitres clos : gomod, yarn 2+, npm,
  mandataires, cargo, pnpm, pip ([etat-en-vigueur.md](etat-en-vigueur.md)). Après bundler restent uv (absent de l'hôte,
  `cadrage-binaires-origine.md`:66), yarn 1 (absent) et Maven.
- **Ce n'est pas un type du service** : sample-app n'utilise que gomod et npm (`banc/rejeu_final.sh`:54, `npm ci` puis
  `go build`). Ce chapitre est de la complétude, comme cargo, pnpm et pip.
- **Point dur nommé d'avance** (`cadrage-binaires-origine.md`:80-83) : « bundler par `bundle` » n'est pas tenu par la règle
  tant qu'une mesure ne montre pas une commande sûre. Trois issues y sont prévues : refus, maintien du téléchargement par
  closure, commande plus étroite (« `gem fetch` par entrée, à mesurer »). Ce cadrage peut donc conclure que closure garde
  son client.
- **Code de Hermeto** (GPL) : lu, jamais copié. Seules des références fichier:ligne figurent ici (Hermeto 0.64.0,
  `hermeto/core/package_managers/bundler/`).

## 1. Lectures préalables (non prédites)

### Ce que fait Hermeto

- **Aucun binaire Ruby ne télécharge.** Hermeto télécharge lui-même chaque `.gem` par aiohttp (`main.py`:108-148), puis
  contrôle les sommes du verrou (`main.py`:153-165). Une entrée sans somme est acceptée avec un avertissement
  (`main.py`:158-160).
- **Ruby ne sert qu'à lire le verrou.** Le script `scripts/lockfile_parser.rb` charge la bibliothèque Bundler
  (`require 'bundler'`) et lit le seul `Gemfile.lock` par `Bundler::LockfileParser` (lignes 3-7). Il est lancé avec
  `PATH` pour seul environnement (`parser.py`:68-72), et `.bundle/` est renommé le temps du lancement « pour empêcher Bundler
  de charger des greffons » (`parser.py`:42-58). Le `Gemfile` doit exister (`parser.py`:33-39), mais il n'est jamais évalué.
- **Gems de plateforme** : elles ne sont gardées que si le champ `binary` est posé ; sinon elles sont sautées avec un
  avertissement (`parser.py`:96-118).
- **Mandataire** : chaque URL est réécrite vers `proxy_url`, avec un en-tête Basic si login et mot de passe sont posés
  (`main.py`:113-140).
- **Dépendances git** : clonées par GitPython (`main.py`:168-177, `gem_models.py`:174-193).
- **Adresse d'une gem de plateforme** : `downloads/<nom>-<version>-<plateforme>.gem`, et le même nom de fichier
  (`gem_models.py`:130-142).
- **Construction** : `BUNDLE_APP_CONFIG` pointe vers une config écrite par Hermeto (`BUNDLE_CACHE_PATH`, `BUNDLE_DEPLOYMENT`,
  `BUNDLE_ALLOW_OFFLINE_INSTALL`, `BUNDLE_VERSION: "system"`…), et les dépôts git sont redirigés par `GIT_CONFIG_*`
  (`main.py`:272-354).

Sous « Aussi au téléchargement » (additif du 2026-12-06T22:23:02Z d'[etat-en-vigueur.md](etat-en-vigueur.md)), closure irait
donc **plus loin que Hermeto** pour bundler, comme pour npm, pnpm et pip.

### Ce que fait closure aujourd'hui

- **Lecteur** : `Gemfile.lock` lu en Go (`lockfiles/others.go`:16-200). Le `Gemfile` doit exister et n'est jamais lu, car il
  est du Ruby (`others.go`:38-40). Les sections `GEM`, `GIT` et `PATH` sont lues ; toute autre section que `CHECKSUMS`,
  `PLATFORMS`, `RUBY VERSION`, `BUNDLED WITH` et `DEPENDENCIES` est refusée.
- **Téléchargement** : le client de closure joint `<remote>/downloads/<nom>-<version>[-<plateforme>].gem`
  (`http://rubygems.org/` est réécrit en `https://`), contrôle les sommes, et écrit `deps/gem/<fichier>` (`closure/sources.go`:142-149). Les sommes
  viennent de `CHECKSUMS` ou d'un complément relu (Q8). Sans l'un ni l'autre, l'entrée est refusée (« no strong digest
  verified », `digest/digest.go`:135-141). C'est le cas de kamal et de gemspec, refusés avec ou sans mandataire
  (`verdicts-mandataire.md`:39).
  Sous mandataire, il passe par la règle `bundler` (`regproxy/plan.go`:57), avec identifiants si posés.
- **Gems de plateforme** : `closure fetch` les télécharge toutes. La façade refuse toute demande binaire de bundler (code 8,
  `hermeto/input.go`:197-204, décision « Refuser » du 11/12). Une demande sans champ binaire laisse-t-elle de côté les gems
  de plateforme du verrou, comme Hermeto ? Non relu : N. *(Additif après la phase 4 : le rejeu 37 donne « MT-base bundler :
  86 200 » sur propshaft, qui a 83 entrées `ruby` et 3 de plateforme (`resultats/rejeu-final-37.log`:284). La façade
  télécharge donc les 3 gems de plateforme, que Hermeto saute sans champ `binary` (`parser.py`:112-118). C'est un écart
  antérieur au chapitre, à nommer à part comme celui de pip, hors de la décision D-B1.)*
- **Dépendances git** : clonées par le vrai git (`closure/git.go`).
- **Témoins portés par bundler** : le client de closure est éprouvé sur bundler, sur propshaft. C'est le cas de MT-403 et
  de MT-sans et MT-faux (`banc/mandataires_temoins.sh`:37 et 132-135, `banc/mt403_bundler.sh`), et des X5 « altéré »,
  « redirige » et « sans-repli » (`banc/konflux_mandataire.sh`:99-103 et 121-130). Ces témoins y ont été déplacés au
  chapitre pnpm, quand pnpm est passé au vrai pnpm.
- **Construction** (pièce E) : `closure env` pose `BUNDLE_CACHE_PATH`, `BUNDLE_FROZEN` et `BUNDLE_DISABLE_SHARED_GEMS`
  (`environment/environment.go`:195-199). C'est le vrai `bundle` qui installe, hors réseau.

### Cas bundler du banc (`~/.cache/supply-chain-argo-l3/fermetures/reel/ruby`)

| Cas | gems `GEM` | dont plateforme | `CHECKSUMS` | `BUNDLED WITH` | particularités |
|---|---|---|---|---|---|
| arturo | 77 | 0 | oui | 4.0.8 | `PATH remote: .` ; le `Gemfile` est un seul `eval_gemfile` |
| kamal | 72 | 5 | **non** | 2.6.5 | `PATH remote: .` (`gemspec`) |
| propshaft | 86 | 3 | oui | 4.0.16 | `PATH remote: .` (`gemspec`) ; cas des témoins MT (`banc/mandataire_commun.sh`:43) |
| gemspec | 54 | 6 | **non** | 2.5.16 | une source `GIT`, une source `http://rubygems.org/` |

Les fermetures de l'oracle (`nous/deps/gem`) gardent toutes les gems de plateforme : 0, 5, 3 et 6. Pour kamal et gemspec,
leurs sommes ne viennent pas du verrou ; closure, lui, refuse ces deux cas sans complément.

### Ruby sur l'hôte (relevé du 2026-12-11, sans lancer `gem` ni `bundle`)

- `ruby 3.3.8` (paquet `ruby3.3` 3.3.8-2ubuntu3.2). `/usr/bin/gem` est présent. Le paquet `ruby-rubygems` 3.6.7 pose
  `/usr/lib/ruby/vendor_ruby/rubygems.rb` (3.6.7), et `/usr/lib/ruby/3.3.0/rubygems.rb` est en 3.5.22. Laquelle `gem` charge :
  N.
- **`bundle` n'est pas au `PATH`**. Il existe sous `/usr/bin/bundle3.3` (paquet `ruby3.3`), en Bundler 2.5.22 ; `gem list` et
  `require 'bundler'` donnent aussi 2.5.22. Le tableau du 06/12 (« absent ») était donc inexact : l'exécutable existe, sous un
  autre nom.
- Trois verrous sur quatre demandent un Bundler plus récent (2.6.5, 4.0.8, 4.0.16) que celui de l'hôte.

### Captures du vrai Nexus

`nexus/captures/rubygems-proxy/` ne garde que des `downloads/*.gem` (corps et `.meta`), **aucun index** : ni
`specs.4.8.gz`, ni `/info/`, ni `/api/v1/dependencies`. C'est le même manque que pour cargo (chapitre cargo, « Mandataire :
les captures du vrai Nexus n'ont pas l'index »).

## 2. Les commandes candidates

| Candidat | Ce qu'il exécute | Prédiction | Issue |
|---|---|---|---|
| `bundle cache --no-install` (ou `bundle lock`, `bundle install`) | **évalue le `Gemfile`**, du Ruby du projet, et avec `gemspec` le `.gemspec` du projet (Ruby aussi) | canari du `Gemfile` écrit (BB-G) | contraire à « il ne faut pas faire exécuter de script de fetch » : **refus prévu**, à confirmer par la mesure |
| `gem fetch <nom> -v <version> --platform <p>`, une fois par entrée, dans un dossier vide | le code de rubygems ; ne lit ni `Gemfile` ni `.gemspec` du projet. Ce qu'il fait de la gem reçue (métadonnée lue ou non, code chargé ou non) : N | aucun code du projet ni des gems (BG-2 sans réseau, BG-2b sur un téléchargement réussi) ; un index distant est lu (BG-4) | **candidat à mesurer** |
| client de closure (état actuel) | aucun binaire | — | repli, comme Hermeto |

Un script Ruby à nous qui appellerait la bibliothèque Bundler pour télécharger **n'est pas un candidat** : ce serait un
outil de closure écrit en Ruby, pas le binaire d'origine.

## 3. Mesures avant toute décision, avec leurs prédictions

Toutes sous `unshare -rn` (sans réseau), `env -i`, `HOME`, `GEM_HOME`, `GEM_PATH`, `GEM_SPEC_CACHE` et `XDG_*` sous un
dossier neuf, `--config-file` vers un fichier vide. `gem fetch` n'a besoin d'aucune source du projet : il est lancé dans un
**dossier vide**. Seul `bundle` (phase 5) travaille sur une copie des sources. Nom, version et plateforme viennent du verrou
et deviennent des arguments : une porte sur leur forme (pas de `-` en tête, caractères d'un nom de gem) est prévue, comme
pour les noms d'espaces de travail de yarn. Script `banc/bundler_binaire.sh`,
écrit après ce cadrage. Journaux dans `resultats/bundler-binaire-N.txt`.

### Phase 1 : `gem` seul, sans mandataire

- **BG-1, version et entrées de l'hôte** : `gem --version` donne 3.6.7 (rubygems de `vendor_ruby`). Confiance moyenne.
  `gem env` relève `Gem.path`, et donc les dossiers `plugins/` de chaque chemin (dont `/var/lib/gems`). `/etc/gemrc` : est-il
  lu malgré `--config-file`, ou faut-il `--norc` ? N.
- **BG-2, code chargé** (strace `-f -e trace=execve,openat`, sur `gem fetch rake -v 13.4.2` sans réseau) :
  - aucun `execve` après celui de ruby. Confiance moyenne ; pip lançait `lsb_release` et `uname`, rubygems lit `RbConfig` ;
  - aucun `.rb` ouvert hors de `/usr/lib/ruby`, `/usr/share/rubygems-integration` et `/usr/lib/x86_64-linux-gnu/ruby` ;
  - canaris `rubygems_plugin.rb` posés dans la copie des sources (racine et `lib/`) : non chargés. Haute confiance ;
  - canari `rubygems_plugin.rb` dans `$GEM_HOME/plugins` : **chargé**. C'est la prédiction qui justifie un `GEM_HOME` neuf.
    Confiance moyenne ;
  - `RUBYOPT=-r<canari>` laissé dans l'environnement : chargé. Il justifie `env -i`. Haute confiance ;
  - `RUBYGEMS_GEMDEPS` pointé vers un `Gemfile` canari : N.
- **Limite de BG-2** : sans réseau, `gem fetch` échoue à l'index, avant d'avoir reçu une gem. BG-2 ne dit donc rien de ce que
  `gem` fait d'une gem reçue. Cela, c'est BG-2b, en phase 3.
- **BG-3, échec sans réseau** : code non nul, message qui nomme la source, pas de fichier `.gem`. Durée et relances : N.

### Phase 2 : les chemins que `gem fetch` demande

Mandataire de banc en mode `copie` sur un dossier **vide** (`banc/mandataire_banc.py`, chaque demande journalisée « 404
<chemin> »), `--clear-sources --source https://127.0.0.1:<port>/repository/rubygems-proxy/`.

- **BG-4, index** : `gem fetch` demande un index avant le `.gem`. Lequel (`specs.4.8.gz` complet, `latest_specs`, `/info/<nom>`
  de l'index compact, `/api/v1/dependencies`, `quick/Marshal.4.8/<nom>-<v>.gemspec.rz`) : N. Si c'est un index `Marshal`, la
  désérialisation d'une donnée distante est à nommer (`Gem::SafeMarshal` dans rubygems 3.6 : N).

### Phase 3 : téléchargement servi

L'index manque aux captures. Deux sources possibles, à choisir après BG-4 :
- recapture par le **vrai Nexus** (mode `relais --capture`, comme pour cargo et les roues pip), qui exige de recréer le
  conteneur Nexus de banc ;
- mode `amont` du mandataire de banc vers rubygems.org, pour une mesure seulement.

Prédictions, sur les 4 cas (une invocation par entrée `GEM`) :
- **BG-2b, code chargé sur un téléchargement réussi** : la même mesure que BG-2 (strace, canaris), sur des gems à extension
  native de propshaft : bigdecimal, json, prism, racc. Aucun `execve` après ruby, aucun fichier ouvert dans la gem reçue hors
  de sa lecture comme archive. Confiance moyenne.
- **BG-5, octets** : chaque `.gem` reçu a le sha256 de `CHECKSUMS` (arturo, propshaft) et celui de la fermeture de l'oracle
  (les 4 cas). Haute confiance. Pour kamal et gemspec, sans `CHECKSUMS`, rien ne contrôlerait le fichier rendu par `gem`
  hors d'un complément relu : la règle Q8 reste la même que pour le client de closure (refus sans complément).
- **BG-6, nom et forme** : le fichier écrit porte le nom `<nom>-<version>[-<plateforme>].gem`, celui de `deps/gem` ; il est
  écrit dans le dossier courant. Haute confiance.
- **BG-7, plateformes** : `--platform x86_64-linux-gnu` donne `nokogiri-1.19.4-x86_64-linux-gnu.gem`, `--platform ruby` la gem
  pure. Une plateforme absente du dépôt (`arm-linux` de gemspec) : N.
- **BG-8, `http://rubygems.org/`** (gemspec) : la source est fixée par closure (`--source` du mandataire ou de rubygems.org
  en `https`), donc l'entrée suit le sort des autres. Haute confiance.
- **BG-9, durée** : de 0,3 à 1 s par invocation, donc 20 à 90 s pour propshaft. Confiance faible.

### Phase 4 : identifiants et redirections (mandataire `--exige-auth`, canaris du banc)

- **BG-10, canal** : login et mot de passe dans l'URL de `--source` sont envoyés en Basic. Haute confiance. Ils seraient alors
  visibles dans la ligne de commande (`/proc/<pid>/cmdline`) : à éviter. Le même effet par `:sources:` d'un `--config-file`
  0600 : N.
- **BG-11, messages** : un 401 ou un 403 n'imprime pas le mot de passe (rubygems masque l'URL : N). Les canaris sont cherchés
  dans la sortie et dans les fichiers écrits.
- **BG-12, redirection** : `gem` suit une redirection vers un autre port ou un autre hôte. Qu'il y renvoie les identifiants :
  N. go, pnpm, npm et pip les renvoyaient.

### Phase 5 : `bundle`, pour confirmer le refus

- **BB-G, évaluation** : sur un banc minimal dont le verrou porte `BUNDLED WITH 2.5.22` (pas de bascule de version
  possible), un `Gemfile` dont la première ligne écrit un fichier canari. `bundle3.3 cache --no-install --all-platforms`
  sans réseau écrit le canari avant tout échec réseau. Haute confiance.
- **BB-V, version, mesurée à part** : sur un verrou `BUNDLED WITH 4.0.16`, Bundler 2.5.22 tente de basculer vers 4.0.16
  (installation, donc réseau) ou avertit. N. Une bascule peut précéder l'évaluation du `Gemfile` : c'est pourquoi BB-G ne
  se mesure pas sur ce verrou.

## 4. Décisions qui reviendront au propriétaire, après les mesures

- **D-B1, commande** : (a) `gem fetch` par entrée, closure gardant portes, contrôle des sommes et SBOM ; (b) closure garde son
  client, comme Hermeto (le binaire d'origine reste celui de la construction, le vrai `bundle` hors réseau) ; (c) refus du
  type.
  - **Prix de (a) pour le banc** : les témoins du client de closure portés par bundler (MT-403, MT-sans, MT-faux, X5
    « altéré », « redirige », « sans-repli ») perdent leur porteur. Il faudra les déplacer sur un autre type servi par le
    client (generic, ou les crates des sdists de pip), ou les réécrire pour `gem`. Les deux sont un changement de banc.
- **D-B2, index** : sous (a), le mandataire doit servir l'index que `gem` demande (BG-4). Un Nexus qui ne le sert pas fait
  échouer bundler.
- **D-B3, canal des identifiants** (sous (a), d'après BG-10 à BG-12).
- **Q7** : l'image de prefetch devrait porter ruby et rubygems.

## 5. Prédictions générales du chapitre (selon l'issue de D-B1)

- **Sous (b)** : l'outil ne change pas, aucun rejeu. Seuls les documents changent.
- **Sous (a)** :
  - `diff_fermetures.py` égal à l'oracle gelé sur les 4 cas Ruby, à ses aléas connus près ;
  - les témoins du client déplacés rendent, sur leur nouveau porteur, les mêmes refus qu'au rejeu 37 ;
  - les témoins bundler réécrits pour `gem` sont prédits à part, avant le code ;
  - construction hors réseau (pièce E) inchangée.
- **Sous (c)** : le type bundler est refusé (code 8 dans la façade) ; les témoins sont déplacés comme sous (a).

## 6. Ce que ce chapitre ne fait pas

- **Le lecteur du verrou reste en Go.** Hermeto lit le verrou par Ruby, mais la règle « aussi au téléchargement » porte sur
  le téléchargement ; aucun autre chapitre n'a remplacé le lecteur de closure.
- Les dépendances git restent clonées par le vrai git, comme pour cargo (« Clones de closure »).
- Rien n'est installé : ruby, `gem` et `bundle3.3` sont déjà sur l'hôte. Aucun lien `bundle` n'est créé.
- La construction (pièce E) n'est pas touchée.

## Mesures des phases 1, 2 et 5 (2026-12-11T13:04:03Z à 13:04:08Z, `banc/bundler_binaire.sh` sur `93a7df23`, journal `resultats/bundler-binaire-1.txt`)

Toutes sous `unshare -rn`. Le dossier de banc (`~/.cache/supply-chain-argo-l3/remplacant-go/bundler-mesures-1`) a été
effacé après la lecture de ses strace ; le journal reste dans `resultats/`.

| Mesure | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| BG-1, version | 3.6.7 | `gem --version` : 3.6.7. `/etc/gemrc` absent sur l'hôte. Avec `GEM_PATH` posé, `gem env` ne donne qu'un chemin, le `GEM_HOME` neuf (pas de `/var/lib/gems`) | **tenue** |
| BG-2, programmes | aucun `execve` après ruby | 3 `execve` : `env -i`, `/usr/bin/gem` (son interpréteur est `#!/usr/bin/env ruby`), `/usr/bin/ruby`. Rien après ruby | **tenue** |
| BG-2, `.rb` hors des dossiers de Ruby | aucun | aucun, sauf le canari de `$GEM_HOME/plugins` quand il est posé | **tenue** |
| BG-2, canaris du dossier courant (racine, `lib/`) | non chargés | non chargés | **tenue** |
| BG-2, canari de `$GEM_HOME/plugins` | chargé | chargé | **tenue** : un `GEM_HOME` neuf est nécessaire |
| BG-2, `RUBYOPT=-r<canari>` | chargé | chargé | **tenue** : `env -i` est nécessaire |
| BG-2, `RUBYGEMS_GEMDEPS` | N | non chargé par `gem fetch` | mesuré |
| BG-3, échec sans réseau | code non nul, source nommée, pas de `.gem` | code 2 ; « Unable to download data from https://rubygems.org/ … (https://rubygems.org/specs.4.8.gz) » ; aucun `.gem` ; 0,13 à 0,21 s, sans relance visible | **tenue** ; durée mesurée |
| BG-4, index | N | 3 demandes, toutes en 404 : `specs.4.8.gz`, `latest_specs.4.8.gz`, `prerelease_specs.4.8.gz`. Les mêmes pour `rake` (ruby) et pour `nokogiri` (`x86_64-linux-gnu`). Aucune demande `/info/`, `/api/` ni `quick/`. Échec en 1,2 s | mesuré |
| BB-G, évaluation du `Gemfile` (verrou 2.5.22) | canari écrit | **canari écrit** ; code 17, « Could not reach host index.rubygems.org » ; `.bundle/config` des sources ouvert ; `/bin/sh`, `stty` et `tput` lancés | **tenue** |
| BB-V, verrou `BUNDLED WITH 4.0.16` | bascule tentée ou avertissement, N | « Bundler 2.5.22 is running, but your lockfile was generated with 4.0.16. Installing Bundler 4.0.16 and restarting using that version. » puis, faute de réseau, « Going on using bundler 2.5.22 ». Le canari est aussi écrit | mesuré : **bascule tentée** |

### Lecture

- **L'index de `gem fetch` est l'index complet**, au format Marshal. rubygems 3.6.7 le lit par
  `Gem::SafeMarshal.safe_load` (`/usr/lib/ruby/vendor_ruby/rubygems/source.rb`:192-194), pas par `Marshal.load`. C'est une
  lecture de rubygems, pas une mesure de sa sûreté.
- **Conséquence pour (a)** : un mandataire doit servir `specs.4.8.gz`, `latest_specs.4.8.gz` et `prerelease_specs.4.8.gz`.
  Le client de closure et Hermeto n'ont besoin que de `/downloads/`. Que le Nexus serve ces index, leur taille, et si `gem`
  les télécharge à chaque invocation ou une fois par `GEM_SPEC_CACHE` partagé : N, en phase 3.
- **`bundle` est confirmé comme refus** : il évalue le `Gemfile` (BB-G), lance des programmes, lit `.bundle/config` des
  sources, et tente d'installer une autre version de Bundler quand le verrou le demande (BB-V). Avec le réseau, ce serait du
  code téléchargé puis exécuté. Combien de verrous du banc le déclencheraient : voir BB-V2 ci-dessous.
- **Rien ne départage encore (a) et (b)** : la phase 3 (téléchargement servi, BG-2b, BG-5 à BG-12) demande le réseau ou un
  Nexus de banc recréé.

## Relecture du conseiller après les phases 1, 2 et 5, et prédictions BB-V2 (relevé `date -u` : 2026-12-11T13:07:54Z, avant le passage)

Lectures faites sans rien lancer :
- **Chemins de `gem fetch` au-delà de l'index** : la spec de chaque gem est demandée sous
  `quick/Marshal.4.8/<nom>-<version>[-<plateforme>].gemspec.rz`, lue par `Gem::SafeMarshal` (`rubygems/source.rb`:125-162,
  `rubygems.rb`:1350). Le `.gem` est demandé sous **`gems/<fichier>`**, et non sous `downloads/` (`rubygems/remote_fetcher.rb`:148).
  En cas d'échec sur une gem de plateforme, un second nom est essayé, celui de `original_name` (`remote_fetcher.rb`:151-160).
  Conséquences pour (a) : les captures actuelles (`downloads/` seul) ne servent pas `gem`, et les témoins
  `--interdit /downloads/actionpack-8.1.3.gem` seraient à réécrire. BG-4 ne donnait qu'un minimum : il s'arrêtait au premier
  404.
- **Ordre dans BB-V** (strace de `bb-4.0.16`) : lecture du verrou, **écriture de `.bundle/config` dans les sources**, puis
  tentative de bascule (résolution DNS), puis seulement évaluation du `Gemfile` (deux fois). Avec le réseau, la bascule
  précéderait donc l'évaluation : c'est le nouveau Bundler téléchargé qui évaluerait le `Gemfile`.
- **Image Nexus** : `docker.io/sonatype/nexus3` est présente sur l'hôte au digest de `banc/nexus_capture.sh`
  (`sha256:2f5fe227…`). Le conteneur et le volume sont à recréer ; aucun tirage d'image n'est nécessaire.

Prédiction avant le passage (`bundler_binaire.sh` en mode « phase 5 seule », mêmes conditions) :
- **BB-V2** : sur les verrous `BUNDLED WITH 2.5.16` (gemspec) et `2.6.5` (kamal), Bundler 2.5.22 tente aussi la bascule
  (« Installing Bundler … and restarting »), plus ancienne comme plus récente. Confiance moyenne : la règle de bascule de
  Bundler 2.5 n'a pas été lue.

## Mesure BB-V2 (2026-12-11T13:07:59Z à 13:08:00Z, `banc/bundler_binaire.sh` en mode « phase 5 seule » sur `2c3982fe`, journal `resultats/bundler-binaire-2.txt`)

| Mesure | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| BB-V2, verrou 2.5.16 | bascule tentée | « Installing Bundler 2.5.16 and restarting using that version », échec hors réseau, reprise en 2.5.22, canari écrit | **tenue** |
| BB-V2, verrou 2.6.5 | bascule tentée | « Installing Bundler 2.6.5 and restarting using that version », même suite | **tenue** |

Dans les deux strace, la résolution DNS de la bascule (lignes 727 et 723) précède la lecture du `Gemfile` (948 et 944),
comme pour 4.0.16. Bundler 2.5.22 bascule donc vers une version plus ancienne comme plus récente. Les quatre verrous du
banc portent une autre version que 2.5.22 ; trois de ces versions sont mesurées (2.5.16, 2.6.5, 4.0.16), 4.0.8 (arturo) ne
l'est pas. Le dossier de banc `bundler-mesures-2` a été effacé après lecture.

### Où en est le chapitre

- **`bundle` est écarté par la session**, en lecture de la règle du propriétaire : il évalue le `Gemfile` du projet (BB-G),
  écrit `.bundle/config` dans les sources, lance `sh`, `stty` et `tput`, et, avec le réseau, installerait puis lancerait
  un autre Bundler avant même cette évaluation (BB-V, BB-V2). Le propriétaire peut contredire cette lecture.
- **`gem fetch` reste le seul candidat « binaire d'origine »**. Mesuré sans réseau : aucun programme enfant, aucun code du
  dossier courant, à condition d'un `GEM_HOME` neuf et d'`env -i`. Il exige du mandataire trois index complets
  (`specs.4.8.gz`, `latest_specs`, `prerelease_specs`), une spec par gem (`quick/Marshal.4.8/`) et les gems sous `gems/`.
  Rien de cela n'est dans les captures actuelles.
- **Non mesuré, faute de téléchargement servi** : BG-2b, BG-5 à BG-12, D-B2 (le Nexus sert-il ces index, et de quelle
  taille), et la reprise de l'index entre invocations (`GEM_SPEC_CACHE` neuf ou partagé).

## Décision du propriétaire pour la phase 3 (relevé `date -u` juste après la réponse : 2026-12-11T13:08:57Z)

Réponse : « Nexus recréé (Reco.) ». La question rappelait les faits mesurés (`bundle` évalue le `Gemfile` et bascule de
version avant ; `gem fetch` exige l'index complet, les specs `quick/` et les gems sous `gems/`), que la session écarte
`bundle` en lisant la règle du propriétaire, et que le chapitre est de complétude.

## Phase 3 : cadrage et prédictions (avant `banc/nexus_gem.sh`)

**Montage**, sur le modèle de `banc/nexus_cargo.sh` (mesure D-C4) :
- Nexus 3.94.0 lancé par son digest (image présente), conteneur `closure-nexus` et volume `closure-nexus-data` neufs,
  configuré par `banc/nexus_banc.py` (lecture anonyme, `rubygems-proxy` vers `https://rubygems.org`). Le script s'arrête si
  un conteneur, un volume ou un mot de passe de banc existe déjà. À la fin, conteneur, volume et mot de passe sont effacés.
- Frontal TLS du banc (`mandataire_banc.py` en `relais --capture`) sur 127.0.0.1:18443. Les captures vont dans un dossier
  **neuf**, `nexus/captures-gem`, dont le manifeste (chemin, sha256) sera commité dans `banc/nexus-captures-gem.sha256`.
  Elles serviront la phase 4 (identifiants, redirections) hors réseau, en mode `copie`.
- `gem fetch` comme en phases 1 et 2 (`env -i`, `GEM_HOME` neuf, gemrc vide, dossier courant vide), sans `unshare` : seul
  le Nexus joint le réseau, et `gem` n'a pour source que le frontal. `SSL_CERT_FILE` vers l'autorité du banc.
- Cas : **propshaft**, une invocation par entrée `GEM` (86, dont 3 de plateforme) ; **arturo** (77, toutes avec
  `CHECKSUMS`) ; les **11 entrées de plateforme** de kamal (5) et gemspec (6).

**Prédictions** :
- **NX-1, ce que sert le Nexus** : 200 pour les trois index, pour les specs `quick/Marshal.4.8/…gemspec.rz` et pour
  `gems/<fichier>`. Confiance moyenne : le format rubygems du Nexus n'a pas été lu.
- **NX-2, taille** : celle de `specs.4.8.gz`, `latest_specs.4.8.gz` et `prerelease_specs.4.8.gz` est relevée (N).
- **NX-3, reprise de l'index** :
  - `GEM_SPEC_CACHE` partagé sur tout un passage : les trois index sont reçus en entier une fois ; ensuite, une demande
    conditionnelle (304) ou aucune. Confiance moyenne ;
  - `GEM_SPEC_CACHE` neuf à chaque invocation (5 gems de propshaft seulement) : les trois index sont reçus en entier à
    chaque invocation. Haute confiance.
- **BG-5, octets** : arturo et propshaft, sha256 de chaque `.gem` égal à celui de `CHECKSUMS` (163 sur 163). Haute confiance.
- **BG-6, nom** : le fichier écrit porte le nom de la fermeture de l'oracle (`nous/deps/gem`), pour chaque entrée. Haute
  confiance.
- **BG-7, plateformes** : les 14 entrées de plateforme (3 de propshaft, 11 de kamal et gemspec) rendent le fichier de leur
  plateforme, au sha256 de l'oracle. Confiance moyenne pour les plateformes `-musl`, `arm-linux` et `x86-linux`, et pour les
  noms à suffixe `-gnu` (Hermeto signale un suffixe qui tombe, `gem_models.py`:131-135).
- **BG-2b, code chargé sur un téléchargement réussi** (strace `execve,openat,connect`, sur bigdecimal, json, prism et racc
  de propshaft) : aucun `execve` après ruby ; aucune connexion hors 127.0.0.1:18443 ; aucun `.rb` ouvert hors des dossiers
  de Ruby ; aucun fichier écrit hors du dossier courant, de `GEM_SPEC_CACHE` et de `HOME`. Confiance moyenne.
- **BG-9, durée** : N, relevée par invocation. La prédiction « 0,3 à 1 s » (confiance faible) tient si l'index n'est pas
  relu en entier à chaque invocation.
- **Charge sur rubygems.org** : le Nexus garde ce qu'il a reçu ; rubygems.org ne voit qu'une demande par fichier et par
  index, plus les revalidations du Nexus (N).

**Additif avant le script** : le frontal en relais ne transmet au Nexus que `Host`, `User-Agent`, `Accept` et
`Authorization` (`banc/mandataire_banc.py`:160-166). Une demande conditionnelle de `gem` (`If-Modified-Since`) y devient
donc une demande entière, et le journal ne note que le code et le chemin. NX-3 se mesure ainsi : **nombre de demandes
d'index par invocation**. Partagé : 3 demandes pour la première invocation, puis 0 ou 3 par invocation (N, c'est ce qui est
mesuré). Neuf : 3 par invocation. Chaque invocation est bornée à 900 s (`timeout`, hors de strace).

## Mesures de la phase 3 (2026-12-11T13:11:26Z à 13:43:01Z, `banc/nexus_gem.sh` sur `c2d8f465`, journal `resultats/nexus-gem-1.txt`)

Nexus 3.94.0 au digest attendu, retiré à la fin (conteneur, volume et mot de passe absents). Captures : 282 fichiers, 86 Mo,
dans `nexus/captures-gem`, manifeste commité (`banc/nexus-captures-gem.sha256`, 564 lignes). 183 invocations de
`gem fetch`, toutes en code 0.

| Mesure | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| NX-1, ce que sert le Nexus | 200 pour les trois index, les specs `quick/` et `gems/` | 200 partout. Mais sur un téléchargement réussi, `gem` ne demande qu'**un** index, `specs.4.8.gz` : `latest_specs` et `prerelease_specs` ne sont jamais demandés. Les trois demandes de BG-4 étaient des replis après un 404 | **tenue** pour les codes ; prédiction des trois index **fausse** |
| NX-2, taille | N | `specs.4.8.gz` : 6 479 491 octets (`application/gzip`) ; 26 599 652 octets une fois décompressé dans `GEM_SPEC_CACHE` | mesuré |
| NX-3, `GEM_SPEC_CACHE` partagé | 0 ou 3 demandes d'index par invocation | **1 par invocation** (86 pour 86 sur propshaft, 77 pour 77 sur arturo). Le frontal ôte `If-Modified-Since` : une revalidation n'y est pas distinguable d'une demande entière, et l'index entier est reçu à chaque fois | mesuré, avec cette limite |
| NX-3, neuf | 3 par invocation | 1 par invocation (5 pour 5) | prédiction **fausse** (même cause que NX-1) |
| BG-5, octets | sha256 = `CHECKSUMS`, 163 sur 163 | **163 sur 163** (propshaft 86, arturo 77) ; et 183 sur 183 égaux à la fermeture de l'oracle | **tenue** |
| BG-6, nom | nom de l'oracle | 183 sur 183 | **tenue** |
| BG-7, plateformes | fichier de la plateforme, sha256 de l'oracle | 14 sur 14 (3 de propshaft, 5 de kamal dont deux `-musl` et un `-gnu`, 6 de gemspec dont `arm-linux` et `x86-linux`), noms et sha256 égaux à l'oracle. Une spec de plus par passage : celle de la gem pure (`nokogiri-<v>.gemspec.rz`), à la première invocation | **tenue** |
| BG-2b, code chargé sur un vrai téléchargement (bigdecimal, json, prism, racc) | aucun `execve` après ruby, aucune connexion hors du frontal, aucun `.rb` hors de Ruby, rien d'écrit hors du dossier courant, de `GEM_SPEC_CACHE` et de `HOME` | 3 `execve` (`env`, `gem`, `ruby`) ; 3 connexions, toutes à 127.0.0.1:18443 ; aucun `.rb` hors de Ruby ; écrits : la spec et l'index dans `GEM_SPEC_CACHE`, la gem dans le dossier courant, et `/proc/self/task/<tid>/comm` (nom d'un fil) | **tenue** |
| BG-9, durée | 0,3 à 1 s (confiance faible) | médiane 9,9 à 10,7 s par invocation (min 9,20 s, max 12,47 s), même avec l'index en cache. propshaft : 864 s pour 86 gems ; arturo : 766 s pour 77 | prédiction **fausse** |

### Lecture

- **Le prix de `gem fetch` est le temps** : environ 10 s par gem, que l'index soit en cache ou non. La cause n'est pas
  mesurée ; l'index décompressé fait 26,6 Mo et rubygems le lit par `Gem::SafeMarshal`, en Ruby. Pour propshaft, c'est
  14 min en série, contre quelques secondes pour le client de closure. Des invocations en parallèle diviseraient ce temps,
  sans le mesurer ici.
- **Sûreté** : sur un vrai téléchargement, `gem fetch` ne lance rien, ne joint que sa source et n'écrit que dans le dossier
  courant et son cache. Il ne lit ni n'exécute rien de la gem reçue qui soit visible dans ces traces.
- **Exigence sur le mandataire** : un seul index (`specs.4.8.gz`, 6,5 Mo par invocation à travers ce frontal), une spec
  `quick/` par gem, et la gem sous `gems/`. Le Nexus 3.94.0 sert les trois.
- **Restent N** : identifiants et redirections (phase 4, hors réseau sur `captures-gem`), et la revalidation de l'index par
  un Nexus en direct.

## Phase 4 : lectures, cadrage et prédictions (relevé `date -u` : 2026-12-11T13:45:45Z, avant `banc/gem_temoins.sh`)

### Lectures (rubygems 3.6.7, sans rien lancer)

- **Plusieurs gems par invocation** : `gem fetch` accepte plusieurs arguments `nom:version`
  (`rubygems/command.rb`:201-212). `--platform` vaut pour toute l'invocation (`commands/fetch_command.rb`, `fetch_gems`).
- **Choix de la plateforme** : `fetch_gems` garde les specs de la plateforme demandée, **sauf s'il n'y en a aucune** : il
  prend alors la plus grande de toutes les plateformes. Sous (a), closure ne garderait donc que le fichier au nom attendu.
- **Arrêt** : une gem introuvable donne le code 2 et l'invocation passe à la suivante (`next`). Une erreur de téléchargement
  (`FetchError`) n'est pas rattrapée par cette boucle.
- **Identifiants** : le Basic ne vient que de l'URL de la demande (`rubygems/request.rb`:144-146). Une redirection suit le
  `Location` (jusqu'à 10, refus de https vers http, `remote_fetcher.rb`:221-234) : l'URL d'arrivée n'a pas d'identifiants.
- **Masquage** : `FetchError` retire le mot de passe du message quand l'URL y figure sous sa forme exacte
  (`remote_fetcher.rb`:28-34, `uri.rb`:66-69). Un mot de passe à caractères échappés : N.
- **Sources de la config** : `Gem.sources` revient à `configuration.sources` quand il est vidé (`rubygems.rb`:927-928). Un
  `:sources:` du `--config-file` sert donc de canal **sans** `--source` ni `--clear-sources` dans la ligne de commande.
- **Cache** : le dossier de `GEM_SPEC_CACHE` est nommé d'après l'hôte, le port et le chemin, sans identifiants
  (`source.rb`:101-106).

### Montage

Hors réseau (`unshare -rn`), mandataire de banc en mode `copie` sur `nexus/captures-gem` (manifeste contrôlé avant), mêmes
isolements qu'en phases 1 à 3. Canaris du banc seulement. Les canaris sont cherchés dans la sortie, dans le contenu des
fichiers écrits **et dans leurs noms**. Peu d'invocations : chacune coûte environ 10 s.

### Prédictions

- **G4-T, temps hors réseau** : une invocation (`rake`) dure encore 9 s ou plus. La cause du temps est alors la lecture de
  l'index, pas le réseau. Confiance moyenne.
- **G4-G, invocation groupée** : les 83 entrées `ruby` de propshaft en une invocation (`--platform ruby`) : code 0, 83
  fichiers au sha256 de `CHECKSUMS`, **un seul** index demandé, durée totale sous 60 s. Confiance moyenne.
- **G4-U, identifiants dans l'URL de `--source`** (`--exige-auth`, identifiants justes) : toutes les demandes « juste », code
  0. Canaris absents des noms et des contenus écrits ; ils sont dans la ligne de commande par construction. Haute confiance.
- **G4-C, identifiants dans `:sources:` d'un `--config-file` 0600**, sans `--source` : toutes les demandes « juste », code 0,
  canaris hors de la ligne de commande. Confiance moyenne.
- **G4-F, mot de passe faux** : 401 à la première demande (l'index), code non nul, aucune autre demande. Canaris absents de
  la sortie (masquage). Confiance moyenne.
- **G4-R, redirection** (mandataire en `--note-auth`, qui note sans exiger ; `--redirige` vers `/hors-prefixe/` du même port,
  puis `--redirige-vers` un second mandataire sur 18444) : `gem` suit ; la demande d'arrivée est notée « **sans** » dans les
  deux cas ; code 0, sha256 juste. Confiance moyenne. Ce serait un écart avec go, pnpm, npm et pip, qui renvoyaient les
  identifiants.
- **G4-403, invocation groupée** (`--exige-auth` et `--interdit gems/actionpack-8.1.3.gem`) : `gem` s'arrête à ce 403, code
  non nul, **aucune** demande après lui. Confiance moyenne (la `FetchError` n'est pas rattrapée).

## Mesures de la phase 4 (2026-12-11T13:46:40Z à 13:47:57Z, `banc/gem_temoins.sh` sur `4b95469a`, journal `resultats/gem-temoins-1.txt`)

Hors réseau, sur `captures-gem` (manifeste contrôlé). Le dossier de banc a été effacé après lecture.

| Mesure | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| G4-T, une gem hors réseau | 9 s ou plus | 9,24 s, code 0, sha256 juste. 3 demandes (index, spec, gem) | **tenue** : le temps vient de la lecture de l'index, pas du réseau |
| G4-G, 83 gems en une invocation | code 0, 83 sha256 justes, 1 index, moins de 60 s | code 0, **83 sur 83**, 1 index, 83 specs, 83 gems, **10,27 s** | **tenue** |
| G4-U, identifiants dans l'URL | tout « juste », code 0, canaris absents | 3 demandes « juste », code 0, aucun canari dans les noms ni les contenus écrits | **tenue** |
| G4-C, identifiants dans `:sources:` (gemrc 0600) | tout « juste », code 0 | 3 demandes « juste », code 0, aucun canari écrit ; rien dans la ligne de commande | **tenue** |
| G4-F, mot de passe faux | 401 à l'index, aucune autre demande, canaris absents de la sortie | code 2 en 0,12 s ; **3** demandes 401 « fausse » (`specs`, `latest_specs`, `prerelease_specs` : les replis de BG-4). La sortie montre `https://canari-login-7f3a:REDACTED@…` : **le login paraît**, le mot de passe est masqué | prédiction **fausse** sur deux points : 3 demandes au lieu d'une ; login affiché |
| G4-R1, redirection relative (`Location: /hors-prefixe/…`, même port) | suivie, « sans », code 0 | **non suivie** : `NoMethodError` dans `https?` (`remote_fetcher.rb`:323, appelé à 230), le `Location` relatif n'ayant pas de schéma. Code 1, aucun fichier, aucune demande après le 302 | prédiction **fausse** ; l'échec est fermé |
| G4-R2, redirection absolue vers le port 18444 | suivie, « sans » | suivie ; la demande d'arrivée est notée **« sans »** ; code 0, sha256 juste | **tenue** : `gem` ne renvoie pas les identifiants après une redirection |
| G4-403, groupe avec un 403 de politique | arrêt au 403, aucune demande après | 403 en 11e et dernière demande ; **0 demande après** ; code 1 ; les 4 gems placées avant actionpack (5e argument) sont écrites, sha256 justes | **tenue** |

### Lecture

- **Le temps se règle en groupant** : une invocation lit l'index une fois (9 à 10 s), puis chaque gem ne coûte que deux petites
  demandes. 83 gems en 10,27 s, contre 864 s pour 86 gems à une invocation par gem.
- **La garde après 401 ou 403 tient en groupe** : `gem` s'arrête à la première erreur de téléchargement. Pour un mot de passe
  faux, il envoie 3 demandes d'index avant de s'arrêter. Le client de closure en envoie 8 sur le même cas (MT-faux bundler,
  `resultats/rejeu-final-37.log`:287, jusqu'à 8 tâches à la fois) : sur ce point, `gem` ne fait pas pire.
  *(Corrigé après relecture du conseiller : la première version disait « contre une pour le client de closure », ce que le
  journal du rejeu 37 dément.)*
- **Identifiants** :
  - ils peuvent passer par un `--config-file` 0600, hors de la ligne de commande (G4-C) ;
  - ils ne suivent pas une redirection (G4-R2), à l'inverse de go, pnpm, npm et pip ;
  - le login paraît dans les messages d'erreur, le mot de passe non (G4-F) ;
  - mot de passe à caractères échappés : N.
- **Redirection relative** : `gem` 3.6.7 plante sur un `Location` sans schéma (G4-R1). L'échec est fermé, mais c'est un défaut
  de rubygems. Le Nexus de banc ne redirige pas les gems (phase 3 : 0 redirection).

## Décision D-B1 du propriétaire (relevé `date -u` juste après la réponse : 2026-12-11T13:58:25Z)

Réponse : « (a) gem fetch (Reco.) ». La question disait que `gem` n'est pas `bundle` et ne lit pas le verrou (closure le
lit et lui passe `nom:version`), et elle donnait le prix de (a) :
- le mandataire doit servir `specs.4.8.gz`, `quick/` et `gems/` (mesuré sur un Nexus 3.94.0 anonyme seulement) ;
- les identifiants ne sont mesurés que sur le banc ;
- environ 10 s de lecture d'index par invocation ;
- les témoins du client sont à déplacer, et un rejeu complet suit ;
- ruby et rubygems doivent être dans l'image (Q7).
D-B2 (index) et D-B3 (canal des identifiants : gemrc 0600) sont répondus par les mesures. `bundle` reste écarté.

## Mesures avant la conception : prédictions G5 (avant le passage)

Mêmes conditions que la phase 4 (hors réseau, `captures-gem`), `banc/gem_temoins.sh` en mode `g5`.
- **G5-P, mot de passe à caractères spéciaux** : mot de passe dérivé du canari, `canari/mdp@91bd:x%y`, échappé dans l'URL du
  `:sources:` du gemrc (`canari%2Fmdp%4091bd%3Ax%25y`).
  - Juste : `request.rb`:144-146 déséchappe, donc l'en-tête est juste et toutes les demandes sont « juste ». Confiance moyenne.
  - Faux (même forme, autre suffixe) : 401, et le mot de passe n'apparaît dans la sortie ni brut ni échappé. Confiance
    moyenne : le masquage remplace la forme de l'URL (`uri.rb`:66-69).
- **G5-X, groupe sur une plateforme autre que `ruby`** : `--platform x86_64-linux-gnu nokogiri:1.19.4 rake:13.4.2`. nokogiri
  rend `nokogiri-1.19.4-x86_64-linux-gnu.gem` ; rake, qui n'a pas de spec de cette plateforme, rend `rake-13.4.2.gem` par le
  repli de `fetch_gems` (la plus grande spec de toutes les plateformes). Code 0. Confiance moyenne. C'est ce repli qui oblige
  closure à ne garder que le fichier au nom attendu.

## Mesures G5 (2026-12-11T13:59:05Z à 13:59:29Z, `banc/gem_temoins.sh g5` sur `e759cab0`, journal `resultats/gem-temoins-2.txt`)

| Mesure | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| G5-P juste (`canari/mdp@91bd:x%y`, échappé dans le gemrc) | tout « juste » | 3 demandes « juste », code 0, sha256 juste ; aucun morceau du mot de passe écrit | **tenue** |
| G5-P faux | 401, mot de passe absent brut et échappé | code 2, 3 demandes 401 ; sortie `https://canari-login-7f3a:REDACTED@…` ; 0 occurrence du mot de passe, brut, échappé ou en morceau | **tenue** (le login paraît, comme en G4-F) |
| G5-X, `--platform x86_64-linux-gnu nokogiri:1.19.4 rake:13.4.2` | nokogiri de la plateforme, rake par repli, code 0 | `nokogiri-1.19.4-x86_64-linux-gnu.gem` et `rake-13.4.2.gem`, sha256 égaux à l'oracle, code 0 | **tenue** : le repli existe, closure ne gardera que le nom attendu |

Le dossier de banc a été effacé après lecture. Les mesures demandées avant la conception sont faites.

## Conception du code (relevé `date -u` : 2026-12-11T14:01:18Z ; à relire par le conseiller avant tout code)

Modèle : `closure/pip.go` (vrai binaire, porte avant, garde des identifiants, fichier attendu seul, contrôle après) et le
déroulé « par le vrai binaire » de `closure/fetch.go` (npm, cargo, pnpm : `launch` n'applique que les règles des entrées,
puis une étape lance le binaire et écrit).

### Entrées concernées

- `IsGemByGem(e)` : `Type == "gem"`, `Source == "registry"`, digest fort présent (verrou ou complément, règle Q8 inchangée,
  appliquée par `launch`). Les entrées `git` restent au vrai git, les `local` inchangées.
- **Source de `gem`** : la racine de l'adresse de l'entrée, sans `downloads/<fichier>` (`http://rubygems.org/` réécrit en
  `https`, comme aujourd'hui). Elle passe la porte d'adresses du client (`f.Net.Check`, liste relue). Sous mandataire, la
  règle `bundler` donne la base du mandataire (`Proxied.Target` sur l'adresse de l'entrée, puis retrait de
  `downloads/<fichier>`) ; une adresse que la règle ne sait pas réécrire est refusée, comme aujourd'hui.

### Portes avant `gem` (chacune refuse l'entrée)

- nom `^[A-Za-z0-9][A-Za-z0-9._-]*$`, version `^[0-9][A-Za-z0-9.]*$`, plateforme `ruby` ou
  `^[a-z0-9_]+(-[a-z0-9_.]+)*$` : aucun argument ne commence par `-` ; le nom attendu `<nom>-<version>[-<plateforme>].gem`
  est un nom de fichier simple ;
- adresse sans requête, fragment ni identifiants (porte actuelle du client).

### Trouver `gem` et `ruby`

- `CLOSURE_GEM` (absolu) ou `gem` du `PATH` ; résolu, il doit mener à un fichier nommé `gem` ou `gem<version>` (une cale
  de mise est refusée). Son interprète est `#!/usr/bin/env ruby` : `CLOSURE_RUBY` (absolu) ou `ruby` du `PATH`, résolu vers
  `ruby` ou `ruby<version>`. Les deux sont liés seuls dans un dossier neuf, qui sera tout le `PATH`.
- Sonde `gem --version` dans l'environnement de `gem` : seul **rubygems 3.6** est admis (mesuré : 3.6.7). **Choix de
  session**, comme « pip 26 seul ».
- `/etc/gemrc` présent : **refus** (`gem` le lit toujours, avant le `--config-file` ; une clé comme `:ssl_verify_mode:` y
  changerait le contrôle TLS). Absent sur l'hôte (mesuré). **Choix de session.**

### Lancement

- **Une invocation par couple (source, plateforme)**, arguments `nom:version` dans l'ordre du verrou,
  `gem fetch <args> --platform <p> --config-file <gemrc>`. Les sources ne sont **jamais** dans la ligne de commande : le
  gemrc (0600, écrit par closure) porte `:sources:` à une seule URL, avec les identifiants du mandataire échappés
  (`url.UserPassword`) quand il y en a (mesuré : G4-C, G5-P).
- Environnement entier : `PATH` = le dossier des liens, `HOME`, `GEM_HOME`, `GEM_PATH` (= `GEM_HOME`), `GEM_SPEC_CACHE`,
  `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_DATA_HOME` neufs par invocation sous `<output>/tmp-gem/<n>` (effacé après),
  `LANG=C.UTF-8`, le `SSL_CERT_FILE` de l'appelant. Rien d'autre (BG-2 : `RUBYOPT` et les greffons de `GEM_HOME` seraient
  chargés). Dossier courant vide, entrée standard vide, 1800 s au plus, pas de fichier core.
- **Invocations en série.** Chacune coûte environ 10 s (lecture de l'index). Sous identifiants, la **garde** est celle de pip :
  la première invocation seule, et après un échec plus aucune invocation avec les identifiants (refus « not run with the
  proxy credentials, after the failure of … »). En série, cela revient à s'arrêter au premier échec sous identifiants.

### Après `gem`

- Dans le dossier courant, **seuls les fichiers attendus** sont pris, au plus un par argument, fichiers réguliers, taille
  bornée (`network.Size`). Un fichier en trop (repli de plateforme de `fetch_gems`, G5-X) refuse l'invocation entière.
- Chaque fichier attendu présent est contrôlé contre ses digests (`digest.Verify`), puis écrit sous `deps/gem/<fichier>` par
  `writeEntry`, au même chemin, avec la même adresse et la même preuve qu'aujourd'hui. Les entrées sans fichier sont refusées
  avec la fin de la sortie de `gem` (identifiants jamais montrés : masquage de rubygems, et closure remplace aussi le login
  et le mot de passe s'ils paraissent).
- `gem` s'arrête à la première erreur de téléchargement (G4-403) : les fichiers déjà écrits et justes sont gardés, comme une
  entrée juste d'une fermeture partielle aujourd'hui.

### Ce qui ne change pas

Lecteur du verrou, SBOM et marques (« Sans marque », Q2), façade (codes, refus binaires), construction (pièce E), dépendances
git, chemins sous `deps/gem`.

### Écarts nommés d'avance

- `gem` suit les redirections absolues (sans identifiants, G4-R2) et plante sur une redirection relative (G4-R1, échec fermé).
- Le login paraît dans les messages de `gem` sur 401 (G4-F) ; closure le remplace dans ses refus.
- Mot de passe faux : 3 demandes d'index (G4-F) avant l'arrêt.
- Environ 10 s par plateforme du verrou (propshaft : 4 invocations, environ 40 s, contre quelques secondes aujourd'hui).
- Les identifiants du mandataire ne sont mesurés que sur le banc.

### Banc et témoins

- **Captures** : les cas bundler du rejeu (`mandataire_commun.sh`, `konflux_mandataire.sh`, `mandataires_temoins.sh`,
  `mt403_bundler.sh`) servent aujourd'hui `nexus/captures`, sans index. Proposé : chaque banc construit sa copie servie
  (union de `captures` et de `captures-gem/rubygems-proxy`, chacune contrôlée par son manifeste), dans son dossier de travail.
- **Témoins bundler gardés, réécrits pour `gem`** : `--interdit`, `--altere`, `--redirige` et `--absent` passent de
  `/downloads/actionpack-8.1.3.gem` à `/gems/actionpack-8.1.3.gem` ; ils éprouvent alors `gem` plus le contrôle de closure.
- **Témoins du client de closure** (redirection hors de la liste, 404 sans repli, archive altérée, garde après 403) : ils
  perdent bundler. Proposé : les porter sur les **sdists de pip-sigstore** (26 sdists, encore au client sous `pypi-proxy`).
  **Choix de session**, à prédire avant le changement de banc.
- Tests unitaires d'abord (portes, gemrc et échappement, groupes, noms attendus, fichier en trop, garde), puis le code, puis
  un essai sur les 4 cas Ruby (`diff_fermetures.py`), puis les bancs, puis les prédictions du rejeu, puis le rejeu 38 complet.

## Additif après relecture de la conception (relevé `date -u` : 2026-12-11T14:04:25Z), avant tout code

### Lectures

- **Erreurs d'index et de spec** : `available_specs` rattrape une `FetchError` d'index, et `spec_for_dependency` celle d'une
  spec `quick/` (`rubygems/spec_fetcher.rb`). La gem est alors « introuvable », et `fetch_gems` passe à la suivante
  (`next`). Seule une erreur sur `gems/` arrête l'invocation (G4-403). Les 3 demandes de G4-F (une seule gem) sont l'index
  puis les deux index des suggestions.
- **Fichiers de config** : `gem` lit `Etc.sysconfdir/gemrc` (`/etc/gemrc`), puis le `--config-file`, puis ceux de `GEMRC` ;
  `--norc` les écarte tous, le nôtre compris (`rubygems/config_file.rb`:66-77, 197-209). Le refus d'un `/etc/gemrc` présent
  est donc nécessaire. `GEMRC` est vidé par l'environnement entier.

### Corrections de la conception

- **Garde** : une invocation groupée **ne s'arrête pas** sur un 401 ou un 403 d'index ou de spec. Sous identifiants, la
  première invocation porte **une seule gem**, comme la première roue de pip ; ensuite, groupes par plateforme, en série,
  arrêt après tout échec. Le prix exact se mesure en G6.
- **Masquage** : la règle du chapitre mandataires (`3e298823`) s'applique : une URL portant « @ » n'est **jamais** montrée
  dans un refus. Un test unitaire porte le canari de G5-P, brut et échappé.
- **Fichier en trop** : il refuse toute l'invocation, fichiers justes compris (pas de garde partielle sur un repli de
  plateforme). Une erreur de `gem` sans fichier en trop garde, elle, les fichiers attendus et justes.
- **Adresse écrite** : `closure.json` garde l'adresse du verrou (`downloads/<fichier>`), alors que `gem` a demandé
  `gems/<fichier>`. **Choix de session** : les deux chemins servent le même fichier chez rubygems.org et chez le Nexus
  (sha256 égaux à l'oracle, phase 3), et le SBOM reste celui d'aujourd'hui.
- **Cas Ruby de `diff_fermetures.py`** : `gem` ne lit pas `--cache`. Comme go, npm, cargo et pnpm dans ce banc, `gem`
  joindra `https://rubygems.org/` (réseau ouvert, `PATH` de l'appelant). kamal et gemspec restent refusés par la règle Q8,
  avant `gem`.
- **Recul nommé** : le client refuse une redirection hors de la liste relue (`resultats/rejeu-final-37.log`:258, code 5).
  `gem` suit une redirection absolue vers tout hôte https (G4-R2), et closure garderait le fichier s'il a le bon digest.
  Un témoin `--redirige-vers` (autre port) sera prédit **en code 0** au rejeu. Le témoin `--redirige` relatif finit en
  refus, mais par un plantage de `gem` (G4-R1) : il ne prouve pas une porte.
- **N nommés** : version préliminaire (`prerelease_specs`, absent des captures) ; `SSL_CERT_FILE` (seules racines ou
  ajout) ; `HTTPS_PROXY` non transmis.

### Prédictions G6 (`banc/gem_temoins.sh g6`, hors réseau, `captures-gem`)

- **G6-F, groupe de 83 avec mot de passe faux** : 3 demandes 401 par gem, donc 249 « fausse », code 2, aucun fichier.
  Confiance moyenne.
- **G6-Q, groupe de 83, identifiants justes, 403 sur la spec `quick/Marshal.4.8/actionpack-8.1.3.gemspec.rz`** : `gem`
  continue après le 403 ; 2 demandes par gem restante (spec et gem), soit 156 après le 403 (actionpack est 5e) ; 82 fichiers
  justes ; code 2. Confiance moyenne.

## Mesures G6 (2026-12-11T14:04:30Z à 14:04:43Z, `banc/gem_temoins.sh g6` sur `37853f21`, journal `resultats/gem-temoins-3.txt`)

| Mesure | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| G6-F, 83 gems, mot de passe faux | 249 demandes « fausse », code 2, aucun fichier | **235** demandes 401 « fausse » en 0,46 s (83 échecs « Could not find a valid gem ») ; code 2 ; aucun fichier ; login affiché, mot de passe masqué | **tenue** sur le fond (`gem` continue après le 401) ; compte faux (235, pas 249) |
| G6-Q, 83 gems, 403 sur la spec d'actionpack | `gem` continue, 156 demandes après le 403, 82 fichiers, code 2 | 403 en 10e position ; **158 demandes « juste » après le 403** (les 2 en plus : `latest_specs` et `prerelease_specs` des suggestions, 404) ; 82 fichiers justes ; code 2 | **tenue** (à 2 demandes près) |

Le dossier de banc a été effacé après lecture.

### Ce que G6 change

- **Dans une invocation groupée, la garde des identifiants ne tient pas** : après un 401 (mot de passe faux) ou un 403 de
  politique sur une spec, `gem` continue d'envoyer les identifiants pour chaque gem restante (235 et 158 demandes). Le client
  de closure, lui, n'envoie plus rien avec les identifiants après un 401 ou un 403 (`network.go`:120-160), et la garde de pip
  arrête tout lancement après un échec.
- **Deux voies sous identifiants** :
  - une gem par invocation : la garde tient (comme pip), au prix d'environ 10 s par gem (propshaft : environ 14 min) ;
  - groupes par plateforme : environ 10 s par plateforme, mais un 401 ou un 403 d'index ou de spec laisse partir jusqu'à
    3 demandes par gem restante avec les identifiants.
  Sans identifiants, la question ne se pose pas : les groupes restent.

## Relecture après G6, et prédictions G7 (`--no-suggestions`), avant le passage

- **Correction de « Ce que G6 change »** : la conception (additif ci-dessus) fait déjà porter une seule gem à la première
  invocation sous identifiants. Un mot de passe faux s'y arrête : 3 demandes (G4-F), pas 235. Les 235 de G6-F ne sont donc pas
  le prix des groupes. Le résidu réel est un 401 ou un 403 qui n'apparaît **qu'après** un premier succès, sur un index ou une
  spec : c'est G6-Q, 158 demandes avec des identifiants justes après un 403 de politique. Un 403 sur `gems/` arrête `gem`
  (G4-403). Le compte de 235 au lieu de 249 reste N.
- **Précédent** : au chapitre mandataires, le propriétaire a validé comme prix nommés 810 demandes refusées pour yarn et 482
  pour npm avec un mot de passe faux, en un lancement (`verdicts-mandataires.md`:72 et 135). Pour pip, une garde a été retenue.
- **`--no-suggestions`** (`commands/fetch_command.rb`, option `--[no-]suggestions`) : les deux index en trop viennent des
  suggestions. Prédictions (`banc/gem_temoins.sh g7`) :
  - **G7-F**, une gem, mot de passe faux, `--no-suggestions` : **1** demande 401, code 2. Confiance moyenne ;
  - **G7-Q**, groupe de 83, 403 sur la spec d'actionpack, `--no-suggestions` : 156 demandes « juste » après le 403 (2 par gem
    restante), 82 fichiers, code 2. Confiance moyenne.

## Mesures G7 (2026-12-11T14:07:11Z à 14:07:24Z, `banc/gem_temoins.sh g7` sur `4aff582c`, journal `resultats/gem-temoins-4.txt`)

| Mesure | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| G7-F, une gem, mot de passe faux, `--no-suggestions` | 1 demande 401, code 2 | **1** demande 401 « fausse », code 2, 0,13 s | **tenue** |
| G7-Q, 83 gems, 403 sur une spec, `--no-suggestions` | 156 demandes « juste » après le 403, 82 fichiers, code 2 | 156 « juste » après le 403, 82 fichiers justes, code 2 | **tenue** |

`--no-suggestions` entre dans la commande : un mot de passe faux s'arrête à **une** demande, comme le client. Le résidu des
groupes reste celui de G6-Q : 2 demandes avec identifiants par gem restante après un 401 ou un 403 venu après un premier
succès. Le dossier de banc a été effacé après lecture.

## Décisions du propriétaire après G7 (relevé `date -u` juste après les réponses : 2026-12-11T14:08:07Z)

- **Garde** : « 1re seule puis groupes (Reco.) ». Sous identifiants, la première invocation porte une seule gem ; ensuite une
  invocation par plateforme, en série, arrêt après tout échec ; `--no-suggestions` toujours. Prix nommé et validé : jusqu'à
  2 demandes avec identifiants par gem restante après un 401 ou un 403 survenu en cours de groupe (G6-Q, G7-Q).
- **Façade** : « Corriger dans ce rejeu (Reco.) ». Sans champ `binary`, la façade ne passe plus que les entrées `ruby` du
  verrou, comme Hermeto (`parser.py`:96-118 ; mesuré au banc Z3 : 83 contre 86, `resultats/nexus-capture-yarn-1.txt`:17,
  écart X3 de `verdicts-mandataire.md`:27). `closure fetch` hors façade garde toutes les plateformes. La question disait que
  la décision « Refuser » du matin avait été validée sans connaître cet écart.

Suite, sans autre question : tests unitaires (portes, gemrc et échappement, masquage des URL à « @ », groupes et première
gem seule, noms attendus, fichier en trop, garde, filtre de plateforme de la façade), puis code, essai, bancs, prédictions du
rejeu 38, rejeu 38 complet.

## Code et essai (2026-12-11)

- **Tests unitaires** commités avant le code (`8e36eb10`), puis le code (`fb5ea33b`) : `closure/gem.go`, branché dans
  `closure.one` (portes et liste relue), dans `fetch.go` (étape après pnpm, comme npm, cargo et pnpm), dans `regproxy`
  (`GemProxy`, `GemLogin`, `GemPassword` depuis le mandataire bundler) et dans la façade (`GemRubyOnly`). Les 9 tests gem et
  toute la suite (`go test ./...`) passent.
- **Essai** (2026-12-11T14:14:08Z à 14:15:11Z, binaire `84700fd81d49d258`, `banc/diff_fermetures.py … ruby`, réseau
  ouvert : `gem` joint `https://rubygems.org/`, journal `resultats/essai-gem-1.txt`) : **4 cas égaux sur 4** à l'oracle gelé
  (`deps/`, `closure.json` octet pour octet, `bom.json` hors ajouts connus). propshaft : 86 fichiers en 47,0 s (une invocation
  `ruby` et trois de plateforme) ; arturo : 77 fichiers en 13,5 s ; kamal et gemspec refusés avant `gem` (règle Q8), comme
  l'oracle.
- **Restent** : les bancs (captures avec index pour les cas bundler, témoins réécrits pour `gem`, témoins du client à
  déplacer, témoin de redirection absolue prédit en code 0), les prédictions du rejeu 38, puis le rejeu 38 complet.

## Corrections après relecture du code (`744364a3`), et prédictions de l'essai de la façade (relevé `date -u` : 2026-12-11T14:20:47Z)

**Corrections** :
- **Source sous mandataire** : elle ne dépend plus du `Target` du téléchargeur. Derrière `--cache`, `network.WithCache` le
  cachait, et `gem` aurait joint `rubygems.org` en direct malgré le mandataire. Sous `GemProxy`, une entrée
  `rubygems.org` a pour source le préfixe du mandataire, jamais `rubygems.org` (`gemSource`, test `TestGemSource`).
- **Échappement** : rubygems déséchappe les identifiants par `CGI.unescape` (`rubygems/uri_formatter.rb`), qui lit « + »
  comme une espace, alors que Go laisse « + » tel quel dans l'URL. closure échappe donc tout octet non réservé.
- **Refus** : chaque entrée refusée nomme sa gem, puisque l'URL masquée ne le fait plus.
- **Client** : `f.gem` est retiré (plus atteint) ; `--cache` non lu pour bundler, noté au journal ; README.

**Essai de la façade** (`banc/gem_facade_essai.sh`, propshaft, `unshare -rn`, mandataire de banc en copie sur
`captures-gem`, variables `HERMETO_BUNDLER__PROXY_*`) :
- **FE-base** (sans identifiants, le mandataire n'exige rien) : code 0 ; **83** gems (la façade saute les 3 de plateforme) ;
  une invocation : 1 index, 83 specs, 83 gems. Haute confiance.
- **FE-juste** (identifiants justes, exigés) : code 0 ; deux invocations (première gem seule, puis 82) : 2 index, 83 specs,
  83 gems, toutes « juste » ; `deps/` égal à FE-base ; aucun canari écrit. Confiance moyenne.
- **FE-faux** : 1 seule demande, 401 « fausse » ; code non nul ; 82 refus « not run with the proxy credentials » ; aucun
  canari dans la sortie ni le journal de la façade. Confiance moyenne.
- **FE-plus** (mot de passe `canari+mdp&91bd`, exigé tel quel) : comme FE-juste. Confiance moyenne : c'est la mesure de
  l'échappement de « + ».
- **FE-sans** (mandataire exigeant, aucun identifiant) : une invocation de 83 gems ; 83 demandes d'index « sans », toutes
  401 (une par gem, `--no-suggestions`) ; code non nul. Confiance moyenne.

## Essai de la façade sous mandataire (2026-12-11T14:21:26Z à 14:22:25Z, `banc/gem_facade_essai.sh` sur `a0c5bd2b`, binaire `ced9cf466f1bbdc7`, journal `resultats/gem-facade-1.txt`)

| Cas | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| FE-base | code 0, 83 gems, 1 index, 83 specs, 83 gems | code 0, 11,6 s, 83 gems, 84 composants ; 1 index, 83 specs, 83 gems | **tenue** |
| FE-juste | code 0, 2 index, 83 + 83, tout « juste », `deps/` égal | code 0, 21,4 s ; 2 index, 83 specs, 83 gems, tout « juste » ; `deps/` égal à FE-base ; 0 canari | **tenue** |
| FE-faux | 1 demande 401, code non nul, 82 refus de la garde, 0 canari | code 5, 1,2 s ; **1** demande 401 « fausse » ; 82 refus « not run with the proxy credentials » ; 0 canari ; le refus nomme `action_text-trix-2.1.19.gem` | **tenue** |
| FE-plus (`canari+mdp&91bd`) | comme FE-juste | code 0, 21,3 s, tout « juste », 83 gems | **tenue** : « + » et « & » passent |
| FE-sans | 83 demandes d'index « sans », 401, code non nul | code 5, 1,3 s ; 83 demandes d'index 401 « sans » | **tenue** |

Le chemin sous mandataire tourne donc comme prévu, façade comprise (83 gems, comme Hermeto). Dossier de banc effacé après
lecture.

## Bancs : inventaire et porteur des témoins du client (relevé `date -u` : 2026-12-11T14:23:37Z)

- **Bancs du rejeu qui lancent bundler** (lus) :
  - `konflux_mandataire.sh` : projet bundler (base réseau ouvert, mesure sous `unshare -rn` sur `captures`), X5 `altere`,
    `redirige`, `sans-repli` sur `/downloads/actionpack-8.1.3.gem` ;
  - `mandataires_temoins.sh` : MT-base, juste, sans, faux bundler sur `captures`, MT-403 bundler ;
  - `diff_fermetures.py` puis `pieces_e.sh` : réseau ouvert, `PATH` du rejeu (`/usr/bin` compris) : rien à changer ;
  - `local_racine.sh` : verrous à la seule gem `PATH`, aucune gem de registre, donc `gem` n'est pas lancé : rien à changer ;
  - `aretes_gestionnaires.py` : lecteur Ruby du verrou seul : rien à changer.
- **Porteur pip minimal, à vérifier** (`banc/pip_porteur_essai.sh`) : une source à un seul `install/requirements.txt` qui
  ne porte que `mdurl==0.1.2` et ses deux sommes (sdist `mdurl-0.1.2.tar.gz`, pur, sans dépendance, dans `captures` avec
  son index). Façade `{"type": "pip", "path": "install"}` sans roues, sous `unshare -rn`, mandataire en copie sur `captures`.
  Prédiction **PP-1** : code 0, un seul fichier `mdurl-0.1.2.tar.gz` téléchargé par le client de closure (2 demandes : index et
  sdist). Confiance moyenne : une absence de `requirements-build.txt` peut faire refuser, ou avertir.

## PP-1 tenue, changements des bancs et prédictions du rejeu 38 (relevé `date -u` : 2026-12-11T14:24:22Z, avant les changements)

**PP-1** (2026-12-11T14:23:42Z à 14:23:45Z, `resultats/pip-porteur-1.txt`) : code 0 ; un seul fichier,
`deps/pip/mdurl-0.1.2.tar.gz` ; 2 demandes (index `simple/mdurl/`, sdist). **Tenue.** Le porteur des témoins du client
sera cette source, avec un second sdist pur, `pyjwt==2.15.1` (dans `captures`, sans dépendance requise), pour que la
garde après un 403 ait au moins une autre archive à retenir.

### Changements des bancs (choix de session « porteur pip minimal », à valider avec le chapitre)

- `mandataire_commun.sh` : `CAPG` (captures avec index rubygems, manifeste `nexus-captures-gem.sha256`) et
  `source_de pip-porteur` (mdurl et pyjwt, lignes tirées de `pip-sigstore`, dépôt git à « origin »).
- `konflux_mandataire.sh` : bundler servi par `CAPG` (mesure, témoins) ; X5 bundler sur `/gems/actionpack-8.1.3.gem` ;
  témoin neuf `redirige-absolue` ; X5 du client (`client-altere`, `client-redirige`, `client-sans-repli`) sur
  `/packages/mdurl/0.1.2/mdurl-0.1.2.tar.gz` du porteur pip.
- `mandataires_temoins.sh` : bundler servi par `CAPG` ; MT-403 bundler sur `/gems/actionpack-8.1.3.gem` ; MT-403q bundler
  (spec `quick/`) ; MT-403 du client sur le porteur pip.

### Prédictions (rejeu 38, lignes touchées ; le reste égal au rejeu 37, à ses aléas connus près)

- **Fermetures** (`diff_fermetures`, réseau ouvert) : 4 cas Ruby égaux, comme l'essai ; bilan 43 sur 43 inchangé.
- **Pièce E** : « propshaft installé (… 84 gems now installed.) » et le témoin « mismatched checksums » inchangés (sortie de
  `closure fetch`, toutes plateformes).
- **konflux bundler** : base code 0 ; mesure code 0 ; X2 `167 200` (1 index, 83 specs, 83 gems) ; X1 **83** fichiers, 83
  marqués avec mandataire, sortie identique hors marque ; X6 0.
- **X5 bundler** :
  - `altere` : code 5, « sha256 digest mismatch » sur actionpack (contrôle de closure après `gem`) ;
  - `redirige` (relatif) : code 5, refus par le plantage de `gem` (« gem fetch failed »), **pas** par une porte ;
  - `redirige-absolue` : **code 0, bom.json écrit** (recul nommé : `gem` suit, closure garde le fichier au bon digest) ;
  - `sans-repli` (réseau ouvert) : code 5, 1 réponse 404, aucune demande à rubygems.org.
- **X5 du client** (porteur pip) : `client-altere` code 5 « digest mismatch » ; `client-redirige` code 5 « redirect outside
  the reviewed list » ; `client-sans-repli` code 5, un 404.
- **MT bundler** : base code 0, `167 200/-` ; juste code 0, `168 200/juste` (première gem seule), sortie égale à la base,
  0 canari ; sans code 5, **83** `401/sans` ; faux code 5, **1** `401/fausse`, 0 canari.
- **MT-403 bundler** (`/gems/`) : code 5 ; 403 au 5e fichier de la seconde invocation ; **0** demande après le 403 ; les
  gems d'avant écrites.
- **MT-403q bundler** (spec `quick/` d'actionpack) : code 5 ; `gem` continue : **156** demandes « juste » après le 403
  (prix validé) ; actionpack seul refusé.
- **MT-403 du client** (porteur pip, `mdurl` interdit) : code 5 ; aucune demande avec identifiants après le 403 (garde du
  client) ; refus de pyjwt « not sent with the proxy credentials, after … 403 » si sa demande vient après.
- **Rejeu** : code de fin comme au rejeu 37 ; durée plus longue d'environ 4 min (MT, konflux, témoins : une dizaine de lots
  `gem` d'environ 10 s ; `diff_fermetures` : environ 1 min de plus).

## Rejeu 38 : une prédiction non tenue, et prédiction corrigée du témoin MT-403 du client (relevé `date -u` : 2026-12-11T15:43:19Z, avant tout changement du banc)

Rejeu 38 sur `caa73a08`, fin 2026-12-11T15:38:24Z, code 0. Les verdicts complets viendront dans
`verdicts-bundler-binaire.md` ; ici, seulement ce qui commande un changement de banc avant eux.

**MT-403 du client, mesuré** : code 5 ; journal `200 simple/mdurl/`, `200 simple/pyjwt/`, `403 …/mdurl-0.1.2.tar.gz`,
`200 …/pyjwt-2.15.1.tar.gz` ; 1 demande « juste » après le 403, 0 refus « after … 403 ». **Prédiction non tenue.** La
prédiction ignorait une borne déjà écrite (`cadrage-pip-binaire.md`, garde : « au plus 8 en vol sinon (comme le client,
`denied`) ») : le client lance 8 téléchargements à la fois (`closure.go`, `launch`), et `network.go` ne lit `denied` qu'avant
d'envoyer. Avec deux sdists, pyjwt part en même temps que mdurl : le témoin ne peut pas montrer la garde, il joue à vide
par construction. Depuis que MT-403 bundler vise `gem`, plus aucun passage du rejeu ne montre la garde `denied` après un
403 (le test Go `auth_test.go`:238-242 la juge, pour 401 et 403).

**Changement du banc (choix de session, à valider avec le chapitre)** : un second porteur, `pip-porteur-15`, dans
`mandataire_commun.sh` : les 15 sdists purs des captures pip (annotated-types, email-validator, id, idna, markdown-it-py,
mdurl, platformdirs, pygments, pyjwt, rich, securesystemslib, sigstore-models, typing-extensions, typing-inspection, urllib3 ;
pycparser écarté pour son marqueur d'environnement, les sdists à crates écartés). MT-403 du client passe sur ce porteur,
**annotated-types interdit** (première ligne du verrou, première lancée). `pip-porteur` (deux sdists) reste celui des
témoins X5 du client (`konflux_mandataire.sh`), inchangés. Rejeu de `mandataires_temoins.sh` seul, sur le binaire du
rejeu 38.

**Prédictions (MT-403 du client sur `pip-porteur-15`)** :
- code 5 ; 15 index servis `200 juste` avant les sdists (lecture des index avant les téléchargements) ;
- un `403 juste` sur `annotated_types-0.8.0.tar.gz` ;
- **au moins un** refus « not sent with the proxy credentials, after …annotated_types-0.8.0.tar.gz: 403 » (14 autres sdists,
  8 lancés à la fois : au moins 6 partent après la fin de la première vague) ; nombre attendu entre 6 et 14 ;
- demandes « juste » après le 403 au journal : **au plus 7** attendu (les 7 autres de la première vague, en vol). Fenêtre
  nommée : une demande lancée entre l'écriture du 403 au journal du mandataire et la pose de `denied` par le client
  compterait aussi ; un compte au-dessus de 7 serait jugé sur cette fenêtre, pas comme un échec de la garde ;
- 0 canari ; les autres lignes de `mandataires_temoins.sh` égales au rejeu 38 à leurs aléas connus près.

## Réouverture : rubygems 4.0 (décision du propriétaire, relevé `date -u` juste après la réponse : 2026-12-18T13:07:53Z)

**Contexte** : le 15/12, la mise à niveau de l'hôte vers Ubuntu 26.10 a remplacé `ruby-rubygems` 3.6.7 par 4.0.18 (3.6.7 n'est
plus dans les dépôts). La porte « rubygems 3.6 seul » refuse donc tous les cas bundler du rejeu 40, et la non-régression de
bundler avec le binaire Maven (`c64ec116`) n'est pas mesurée (`verdicts-maven-binaire.md`, rejeu 40). Question posée avec
trois réponses (rubygems 3.6 épinglé pour le banc, Reco. ; mesurer rubygems 4.0 ; valider Maven avec la réserve).
**Réponse : « Mesurer rubygems 4.0 »**. Rien n'est installé. Le chapitre Maven attend la fin de cette réouverture.

### Ce qui change sur l'hôte (relevé `dpkg.log`, 15/12)

`ruby-rubygems` 3.6.7-2ubuntu2 → 4.0.18-1 ; `ruby3.3` et `libruby3.3` 3.3.8-2ubuntu3.2 → 3.3.8-2.2ubuntu4.1 ;
`rubygems-integration` 1.19build1 → 1.20.1 ; aucun paquet `ruby-bundler` (le `bundle3.3` vient de `ruby3.3`).

### Lectures de rubygems 4.0.18 (`/usr/lib/ruby/vendor_ruby`, sans rien lancer)

Les points lus sur 3.6.7 (phase 4) se retrouvent à l'identique, aux numéros de ligne près :
- `fetch_command.rb` `fetch_gems` : plusieurs `nom:version` par invocation, plateforme de `Gem.platforms.last`, repli sur
  toutes les plateformes si aucune spec de la plateforme demandée, `next` sur une gem introuvable (code 2), `source.download`
  hors de tout `rescue` ;
- `remote_fetcher.rb`:224-232 : 10 redirections au plus, refus de https vers http ;
- `request.rb`:145-147 : Basic tiré de l'URL de la demande seule ;
- `rubygems.rb`:978-981 : `Gem.sources` revient à `configuration.sources` (canal `:sources:` du `--config-file`) ;
- `source.rb`:84-89 : cache des specs nommé d'après l'hôte, le port et le chemin.

Non lu : le chemin de l'index que `SpecFetcher` demande (la phase 2 le mesure), le chargement des greffons de `GEM_HOME`
(la phase 1 le mesure), le masquage du mot de passe (G4-F le mesure).

### Plan de mesure (bancs du chapitre, inchangés, hors réseau)

1. `banc/bundler_binaire.sh` (phases 1, 2 et 5) dans un dossier neuf ; référence `resultats/bundler-binaire-1.txt`.
2. `banc/gem_temoins.sh` en modes g4 (sans argument), g5, g6 et g7, sur `nexus/captures-gem` (manifeste contrôlé par le
   script) ; références `resultats/gem-temoins-1.txt` à `-4.txt`.

Les commentaires d'en-tête des scripts nomment 3.6.7 ; ils ne contrôlent pas la version et ne sont pas changés. `nexus_gem.sh`
(vrai Nexus, réseau) n'est rejoué que si la phase 2 montre un chemin d'index nouveau, absent des captures.

### Prédictions (avant les passages)

- **RG4-1, phase 1** : `bg1-version` rend 4.0.18 ; `bg1-env` montre `https://rubygems.org/` comme seule source ;
  `bg2-base`, `bg2-plugin`, `bg2-rubyopt` et `bg2-gemdeps` : code 2, même message (`specs.4.8.gz` introuvable) ; le greffon
  de `GEM_HOME/plugins` est encore chargé (canari `gemhome-plugins`) et `RUBYOPT` aussi. Confiance moyenne.
- **RG4-2, phase 2** : `bg4-rake` et `bg4-nokogiri` demandent les trois mêmes chemins, tous 404 : `specs.4.8.gz`,
  `latest_specs.4.8.gz`, `prerelease_specs.4.8.gz`. Confiance moyenne (un passage à l'index compact changerait ce point, et
  rendrait les captures insuffisantes).
- **RG4-3, phase 5** : `bundle3.3` reste Bundler 2.5.22 (code 17, « Could not reach host index.rubygems.org ») ; `bb-4.0.16`
  tente encore d'installer 4.0.16. Confiance moyenne.
- **RG4-4, g4** : mêmes codes, mêmes nombres de `.gem` écrits, tous au sha256 de `CHECKSUMS`, mêmes canaris ; G4-403 : 403
  en position 11 sur 11, 0 demande après ; durées de 9 à 11 s par invocation à ± 3 s près. Confiance moyenne.
- **RG4-5, g5** : mêmes lignes que `gem-temoins-2.txt` (G5-X : 2 fichiers, dont le repli de plateforme). Confiance moyenne.
- **RG4-6, g6** et **RG4-7, g7** : mêmes codes, mêmes fichiers écrits (0 et 82), mêmes canaris ; comptes de demandes égaux
  (235 et 1 « fausse » ; 403 en position 10, 158 et 156 demandes après). Confiance basse pour les comptes.

Si tout tient, les mesures du chapitre valent pour 4.0.18. La suite serait alors une question au propriétaire sur la porte
(rubygems 4.0 seul, ou 3.6 et 4.0), puis tests, code, contrôle des cas bundler du rejeu et rejeu complet. Un écart arrête ici
pour lecture.

## Mesures RG4 (2026-12-18, `bundler_binaire.sh` de 13:09:18Z à 13:09:23Z ; `gem_temoins.sh` g4, g5, g6, g7 de 13:09:41Z à 13:11:41Z ; sur `e4fe084a`)

Journaux : `resultats/bundler-binaire-rg4.txt`, `resultats/gem-temoins-rg4-g4.txt` à `-g7.txt` (`$HOME` remplacé par `~`).
Diff entier lu contre les journaux de 3.6.7.

| Code | Mesure | Verdict |
|---|---|---|
| RG4-1 | `bg1-version` : 4.0.18 ; source seule `https://rubygems.org/` ; `bg2-*` : code 2, même message ; canaris `gemhome-plugins` et `rubyopt` présents comme avant. **En plus** dans `bg1-env` : `:ssl_ca_cert => "/etc/ssl/certs/ca-certificates.crt"` ; `:backtrace => true` n'y paraît plus | **tenue**, avec un fait nouveau (voir plus bas) |
| RG4-2 | `bg4-rake` et `bg4-nokogiri` : les trois mêmes demandes, toutes 404 (`specs`, `latest_specs`, `prerelease_specs` en `.4.8.gz`) | **tenue** : les captures restent suffisantes, `nexus_gem.sh` n'est pas rejoué |
| RG4-3 | `bundle3.3` : code 17 dans les deux cas, mêmes messages ; en plus, des avertissements « already initialized constant Gem::Platform::X64_LINUX » (Bundler 2.5.22 de `ruby3.3` face à rubygems 4.0) | **tenue** |
| RG4-4 | g4 : mêmes codes, mêmes `.gem` écrits (1, 83, 1, 1, 0, 0, 1, 4), tous au sha256 de `CHECKSUMS`, mêmes canaris ; G4-403 : 403 en position 11 sur 11, 0 demande après ; durées de 8,4 à 9,3 s | **tenue** |
| RG4-5 | g5 : mêmes lignes (G5-X : 2 fichiers, dont le repli de plateforme, sha256 égaux à l'oracle) | **tenue** |
| RG4-6, RG4-7 | g6 et g7 : mêmes codes, fichiers (0 et 82), canaris ; comptes égaux (235 et 1 « fausse » ; 403 en position 10, 158 et 156 demandes après) | **tenues** |

### Fait nouveau : le magasin TLS de gem s'élargit sous Debian

- **Lu** : `rubygems/defaults/operating_system.rb`, du paquet `rubygems-integration` 1.20.1, pose par défaut
  `ssl_ca_cert: '/etc/ssl/certs/ca-certificates.crt'`. Son commentaire dit que rubygems 4.0 ne livre plus qu'une racine
  (`ssl_certs/…/GlobalSign.pem`). `request.rb`:66-79 construit le magasin par ajouts : `set_default_paths` (qui suit
  `SSL_CERT_FILE`), puis les racines livrées, puis `ssl_ca_cert`.
- **Effet** : quand l'appelant pose `SSL_CERT_FILE` pour restreindre la confiance (racines privées seules), gem 4.0 sous
  Debian ou Ubuntu fait **aussi** confiance à toutes les racines du système. Sans `SSL_CERT_FILE`, rien ne change (le défaut
  d'OpenSSL est déjà ce magasin). Lu, et vu dans `gem env` ; **non mesuré** par une connexion.
- **Remède possible, non mesuré** : `config_file.rb`:196-210 fusionne la configuration de l'utilisateur (`--config-file`)
  **après** les défauts du système. Le gemrc de closure pourrait donc poser `:ssl_ca_cert:` lui-même (par exemple au
  `SSL_CERT_FILE` de l'appelant quand il est posé), ce qui retirerait l'ajout de Debian.

### Ce que RG4 établit

Les mesures du chapitre bundler valent pour rubygems 4.0.18, sur tout ce que les bancs du chapitre mesurent (codes, fichiers
écrits, sha256, canaris, demandes, garde après 403, redirections, repli de plateforme). Restent au propriétaire : la porte
(rubygems 4.0 seul, ou 3.6 et 4.0) et le traitement du magasin TLS élargi. Ensuite : tests, code, contrôle des cas bundler
du rejeu avec le binaire Maven, rejeu complet.

## Relecture du conseiller après RG4 : le magasin TLS, à mesurer (relevé `date -u` : avant le passage, voir le commit)

Le « fait nouveau » de 696c984d ne sépare pas les trois sources du magasin : `set_default_paths` lit aussi le dossier par
défaut d'OpenSSL (`/usr/lib/ssl/certs`, lien vers `/etc/ssl/certs`) quand seul `SSL_CERT_FILE` est posé ; les racines livrées
par rubygems (`get_cert_files`, déjà ajoutées en 3.6.7) ; le `ssl_ca_cert` de `rubygems-integration`. closure ne passe que
`SSL_CERT_FILE` (`gem.go`:200-201), jamais `SSL_CERT_DIR`. L'état en vigueur disait déjà « `SSL_CERT_FILE` (seules racines ou
ajout, non mesuré) ».

**Banc** `banc/gem_magasin.sh` : sous `env -i` comme closure (PATH réduit, HOME et GEM_HOME neufs, `--config-file`), `ruby`
charge rubygems, puis appelle `Gem::Request.configure_connection_for_https` (le code de gem qui construit le magasin) sur une
connexion non ouverte, et demande au magasin s'il valide deux certificats : **P**, la racine publique `ISRG_Root_X1` du système
(hors GlobalSign), et **B**, une autorité de banc créée pour l'occasion (clé jetable, dans le dossier du banc). Aucune connexion.

**Prédictions** :
- **TM-1**, `SSL_CERT_FILE` = B seule, gemrc vide : P validée (par le dossier par défaut d'OpenSSL), B validée. Confiance moyenne.
- **TM-2**, idem avec `SSL_CERT_DIR` sur un dossier vide : P **validée** (par le `ssl_ca_cert` de Debian), B validée. Confiance
  moyenne.
- **TM-3**, comme TM-2, gemrc avec `:ssl_ca_cert:` = B : P **refusée**, B validée. Confiance moyenne.
- **TM-4**, comme TM-1, gemrc avec `:ssl_ca_cert:` = B : P validée (le dossier par défaut reste), B validée. Confiance moyenne.
- **TM-0**, sans `SSL_CERT_FILE`, gemrc vide : P validée, B refusée. Haute confiance.

Lecture attendue si tout tient : sous closure (TM-1), `SSL_CERT_FILE` n'a jamais restreint gem aux seules racines données, ni
en 3.6.7 (même `set_default_paths`) ni en 4.0.18 : l'ajout de Debian ne change rien à ce cas, et le « fait nouveau » de
696c984d ne crée pas de prix nouveau. La réserve de l'état (« ajout ») serait alors mesurée, et « seules racines » écarté.

## Mesures TM (2026-12-18T13:14:30Z, `banc/gem_magasin.sh` passage 2 sur `304a6287`, journal `resultats/gem-magasin-2.txt`)

Passage 1 (`resultats/gem-magasin-1.txt`) : échec du banc, la sonde ne chargeait pas `rubygems/openssl` (`Gem::HAVE_OPENSSL`
non défini). Corrigé avant le passage 2. Le gemrc est donné par `GEMRC` (fusionné après la configuration de l'utilisateur,
`config_file.rb`:200-210), et non par `--config-file` : même rang face aux défauts du système.

| Code | Mesure | Verdict |
|---|---|---|
| TM-0 | P validée, B refusée | **tenue** |
| TM-1 | P validée, B validée | **tenue** |
| TM-2 | P validée, B validée | **tenue** |
| TM-3 | P **refusée**, B validée | **tenue** |
| TM-4 | P validée, B validée | **tenue** |

Les cinq cas voient `racines livrées ["GlobalSign.pem"]` et, sauf gemrc, `ssl_ca_cert "/etc/ssl/certs/ca-certificates.crt"`.

### Lecture, et correction de 696c984d

- **Sous closure** (TM-1 : `SSL_CERT_FILE` seul, sans `SSL_CERT_DIR`), gem fait confiance aux racines du système **par le
  dossier par défaut d'OpenSSL**. TM-4 le sépare : `ssl_ca_cert` de Debian retiré par le gemrc, P reste validée.
- **L'ajout de `rubygems-integration` 1.20.1 ne change donc rien au cas de closure.** Il ne pèse que si l'appelant pose aussi
  `SSL_CERT_DIR` (TM-2 contre TM-3), ce que closure ne transmet pas. Le « fait nouveau » de 696c984d n'est pas un prix
  nouveau ; son « remède possible » ne sert pas sous closure.
- **Réserve de l'état mesurée** : pour gem, `SSL_CERT_FILE` est un **ajout** aux racines du système, pas une restriction (« seules
  racines » écarté). Mesuré sur 4.0.18 ; pour 3.6.7, même chemin `set_default_paths` (lu, non mesuré).

### Ce que RG4 et TM ne couvrent pas (à mesurer après la décision sur la porte)

- **Le chemin de closure** : RG4 mesure `gem` seul. La sonde de `FindGem`, le gemrc écrit par closure, `gem_facade_essai.sh`
  et les cas bundler du rejeu ne passeront qu'avec la porte changée.
- **La construction** : `pieces_e` lance `bundle install` avec le Bundler 2.5.22 de `ruby3.3`, sous rubygems 4.0 ; RG4-3
  montre déjà des avertissements de constantes redéfinies. « propshaft installé » et le refus du témoin demanderont une
  prédiction à part, à confiance basse.
- **La phase 3** (vrai Nexus, BG-5 à BG-9) n'est pas rejouée : RG4-2 montre les mêmes chemins d'index, et les captures servent
  les témoins, mais le comportement face au vrai Nexus n'est pas remesuré.

## Décision du propriétaire sur la porte (relevé `date -u` juste après la réponse : 2026-12-18T13:17:38Z)

Question : porte de version de gem après RG4 et TM. **Réponse : « rubygems 4.0 seul (Reco.) »**. 3.6 devient refusée, comme
« pip 26 seul » ; l'image de prefetch devra porter rubygems 4.0 (Q7).

### Changements prévus (tests d'abord, puis code)

- `gem.go` : `RubygemsMinor` passe à `"4.0"` ; refus « only rubygems 4.0 is admitted (measured: 4.0.18) » ; commentaire
  d'en-tête aligné. Rien d'autre ne change dans l'outil.
- `gem_test.go` : la fausse commande rend 4.0.18 ; `TestFindGem` refuse 3.6.7 (l'ancienne admise), 3.7.2 et 4.1.0 avec le
  nouveau libellé, et admet 4.0.18.
- `fermeture/README.md` : « only rubygems 4.0 is admitted ».

### Prédictions

- **RP-1, tests avant le code** : `go test ./internal/closure/` échoue sur `TestFindGem` seul (4.0.18 refusée par la porte
  3.6 ; 3.6.7 admise là où le test attend un refus). Les autres tests de gem (`gemRun`) **échouent aussi**, puisque leur
  fausse commande rend 4.0.18 et que `gemDownloads` passe par `FindGem`. Haute confiance.
- **RP-2, après le code** : `go vet` passe, les 19 paquets de tests sont verts.
- **RP-3, `diff_fermetures` famille ruby seule**, nouveau binaire, réseau ouvert : « bilan : 4 cas égaux sur 4 », comme au
  rejeu 39 (lignes ruby du 39 : arturo et propshaft égaux, gemspec et kamal refus communs). Confiance moyenne.
- **RP-4, `gem_facade_essai.sh`** (façade sous mandataire, hors réseau), nouveau binaire : mêmes lignes que
  `resultats/gem-facade-1.txt` (FE-base à FE-sans), aux durées près. Confiance moyenne.
- **RP-5, rejeu 41** (complet, nouveau binaire) : toutes les lignes bundler reviennent à celles du rejeu 39 (`pieces_e` :
  « propshaft installé » et témoin refusé, à confiance **basse** : Bundler 2.5.22 sous rubygems 4.0 ; Konflux mandataire,
  X5, MT bundler, `ruby/*`) ; « bilan : 43 cas égaux sur 43 » ; les lignes Maven égales au rejeu 40 ; **PW2 reste sans cible**
  (code 0, 1 roue : aucun python de l'hôte ne porte un pip autre que 26, relevé ce jour ; les pythons de Nix n'ont pas de
  pip) ; le reste égal au rejeu 40 à ses aléas connus près.

## Tests, code, RP-1 à RP-4 (2026-12-18)

| Code | Mesure | Verdict |
|---|---|---|
| RP-1 | tests `7c1af0b5` avant le code : `TestFindGem` (3.6.7 admise par l'ancienne porte, l. 212), `TestGemDownloads` et `TestGemGuard` (4.0.18 refusée) échouent | **tenue** |
| RP-2 | code `3def1281` : `go vet` passe, 19 paquets verts ; binaire `e282a404…` | **tenue** |
| RP-3 | `diff_fermetures` famille ruby, binaire `e282a404`, de 13:19:09Z à 13:20:10Z : « bilan : 4 cas égaux sur 4 » ; arturo (77 fichiers) et propshaft (86) égaux à l'oracle, `closure.json` octet pour octet ; gemspec et kamal refus communs ([resultats/ruby-rp3.txt](resultats/ruby-rp3.txt)) | **tenue** |
| RP-4 | `gem_facade_essai.sh`, de 13:20:15Z à 13:21:07Z : mêmes lignes que `gem-facade-1.txt` (83 gems, 84 composants, 82 refus sous mot de passe faux, 0 canari), sauf « rubygems 4.0.18 » dans la ligne gem, les durées, et la première erreur de `fe-sans`, qui nomme maintenant les gems de l'invocation (correction jointe du chapitre yarn 1, validée le 14/12) ([resultats/gem-facade-rp4.txt](resultats/gem-facade-rp4.txt)) | **tenue** |

**Avant le rejeu 41** : binaire attendu `e282a404c3f7077868c7c7fd3244b784afb8929e3ca1a0a67f01222985abb9a2` (même code, même
chaîne) ; durée attendue autour de celle du rejeu 39 (71 min 39 s), les cas bundler ayant de nouveau à télécharger :
60 à 80 min. RP-5 inchangée.

## Rejeu 41, RP-5 (2026-12-18)

Rejeu complet sur `52e6134a`, de 13:21:24Z à 14:46:07Z (84 min 43 s), code 0, binaire `e282a404…` comme attendu
([resultats/rejeu-final-41.log](resultats/rejeu-final-41.log)). Lu par `diff` entier face au rejeu 39 (bundler) et au
rejeu 40 (Maven et le reste).

| Point de RP-5 | Mesure | Verdict |
|---|---|---|
| `pieces_e` bundler | « propshaft installé (Bundle complete! 7 Gemfile dependencies, 84 gems now installed.) » et « bundler témoin : refus : Bundler found mismatched checksums », lignes du 39 : Bundler 2.5.22 installe sous rubygems 4.0.18 | **tenue** (prédite à confiance basse) |
| Konflux mandataire bundler, X1/X2/X6 | base et mesure code 0, 167 demandes 200, 83 fichiers marqués, sortie identique hors marque, 0 URL du mandataire : lignes du 39 | **tenue** |
| X5 bundler | altere (sha256), redirige (gem fetch), redirige-absolue (code 0, un 302, servi par le port 18444), sans-repli (un 404) : lignes du 39 | **tenue** |
| MT bundler | base, juste (égal, 88 fichiers), sans (83 × 401), faux (1 × 401), 403q (156 demandes après le 403, 82 gems) : lignes du 39. MT-403 : mêmes nombres que le 39 (11 × 200, un 403, 0 demande après, 79 refus, 4 gems) ; le libellé ajoute « 403 servi sur : …/actionpack-8.1.3.gem » et « lignes Forbidden 403 : 79 », mesure du banc posée par `4016b231` (11/12, après le 39) et jamais servie au 40 | **tenue** ; libellé du MT-403 mesuré pour la première fois dans un rejeu complet |
| `diff_fermetures` | « bilan : 43 cas égaux sur 43 ; écarts : [] » | **tenue** |
| Maven | toutes les lignes qui nomment Maven égales au 40, durées et dossier mis à part (`maven_e2e`, MC1-MC10, `generic_e2e_maven`, Konflux maven 1010 composants) | **tenue** |
| PW2 | « code 0 en 1 s ; roues 1 ; sdists 1 » : sans cible, comme prédit | **tenue** (le témoin ne prouve rien tant qu'un pip autre que 26 manque) |
| le reste face au 40 | relu après normalisation des durées, heures et dossiers des deux côtés : aléas déjà vus seulement, nombres de demandes des témoins pnpm et du porteur pip, PW4b (la roue nommée par la garde change avec l'ordre d'arrivée) et PW10 (329 roues et 1 refus, contre 327 et 3 : la garde arrête plus ou moins tôt selon l'ordre), connexions 443 de yarn (32 contre 34, 52 contre 51), version de mise dans les refus de cale (2026.12.10), et l'oracle `fermer.py` sur les doublons generic (2 sorties sur 4 passages, déjà au 38). Un aléa nouveau, **côté Hermeto** : sur `fichier-dossier`, Hermeto laisse `deps/generic/a/x.bin` vide après son `FetchError` (rien au 39 ni au 40) ; la ligne closure est égale | **tenue**, un aléa Hermeto nouveau, non expliqué |

**Durée** : 84 min 43 s, hors de la fourchette écrite avant le rejeu (60 à 80 min) : **démentie**. Le 39 avait pris
71 min 39 s ; la cause des 13 minutes de plus n'est pas mesurée.

**Après le rejeu** : `nous` de `java-e2e` rend 1008 OK sur 1008 ; greffon conforme à `banc/maven-greffon.sha256` ;
dossier du rejeu (60 Go) effacé, 124 Go libres sur `/home`.

**Ce que le rejeu 41 établit** : sur l'hôte en Ubuntu 26.10 (rubygems 4.0.18), la porte « rubygems 4.0 seul » rend au
chapitre bundler toutes ses lignes du 39, et le chapitre Maven garde ses lignes du 40. Ce qu'il n'établit pas : PW2 reste
sans cible ; la porte refuse désormais rubygems 3.6 (aucun hôte en 3.6 n'est mesuré, aucun n'existe ici) ; la porte 4.0
n'est mesurée que sur 4.0.18, sur un seul hôte ; **la phase 3 (vrai Nexus, BG-5 à BG-9) n'est pas rejouée sous
rubygems 4.0** (troisième point de « Ce que RG4 et TM ne couvrent pas », resté ouvert : le rejeu couvre les deux premiers).

## Validation (2026-12-18)

Réouverture validée par le propriétaire : « Je valide (Reco.) », relevé juste après la réponse : 2026-12-18T14:54:12Z, à la
question qui citait le rejeu 41 (43 sur 43, bundler revenu au 39), la mesure sur 4.0.18 seule, le refus désormais de
rubygems 3.6 et la phase 3 non rejouée sous 4.0 (l'option « Rejouer la phase 3 » était offerte). La phase 3 sous
rubygems 4.0 reste un reste nommé de l'état en vigueur.

## Phase 3 sous rubygems 4.0 : décision, montage et prédictions (relevé `date -u` : 2026-12-18T15:34:53Z, avant le passage)

**Décision** : « Phase 3 bundler 4.0 (Reco.) », relevé `date -u` juste après la réponse : 2026-12-18T15:33:38Z. Les autres
options étaient « uv à sec » et « Bilan et Q7 ». La question rappelait que la porte n'admet plus que rubygems 4.0, alors que
le vrai Nexus n'a été mesuré que sous 3.6.7.

**Contrôles avant le passage** :
- l'image Nexus est sur l'hôte au digest de `banc/nexus_capture.sh` (`sha256:2f5fe227…`, relevé par `podman image
  inspect`) : rien à tirer ;
- aucun conteneur `closure-nexus`, aucun volume `closure-nexus-data`, aucun `admin.secret` ;
- `gem` 4.0.18 et ruby 3.3.8 sur l'hôte ; sous 4.0.18, `gem fetch` demande encore la spec sous
  `quick/Marshal.4.8/` (`rubygems.rb`:1396, `source.rb`:110-160) et la gem sous `gems/<fichier>`
  (`remote_fetcher.rb`:149 et 159). C'est lu, pas mesuré.

**Montage** : `banc/nexus_gem.sh`, inchangé sauf un second argument facultatif qui nomme un dossier de captures **neuf**,
`nexus/captures-gem-40`, et son manifeste `banc/nexus-captures-gem-40.sha256`. Les captures de 3.6.7 (`captures-gem`, lues
par les témoins et le rejeu) et leur manifeste ne sont pas touchés. Mêmes cas qu'au 11/12 : propshaft et arturo, en une
invocation par entrée, avec `GEM_SPEC_CACHE` partagé ; les plateformes de kamal et gemspec ; 5 gems de propshaft avec un
cache neuf ; BG-2b sous strace. La référence est `resultats/nexus-gem-1.txt`. Le passage ne lance que `gem`, pas closure :
le chemin de closure sous 4.0 est déjà couvert par RP-3, RP-4 et le rejeu 41, sur captures ou par le réseau.

**Prédictions** :
- **N4-1, codes** : 183 invocations, toutes en code 0. Haute confiance.
- **N4-2, BG-5 à BG-7** : 163 sur 163 au sha256 de `CHECKSUMS`, 183 sur 183 au nom et au sha256 de l'oracle, 14 sur 14
  entrées de plateforme justes. Haute confiance : les gems publiées ne changent pas.
- **N4-3, NX-1 et NX-3** : 200 partout ; une demande d'index (`specs.4.8.gz`) par invocation, avec cache partagé (86 pour
  86, 77 pour 77) comme avec cache neuf (5 pour 5) ; `latest_specs` et `prerelease_specs` ne sont jamais demandés.
  Confiance moyenne : RG4-2 ne montrait que les replis après un 404.
- **N4-4, captures** : mêmes 282 chemins que `captures-gem` (1 index, 141 specs `quick/`, 140 gems). Les 281 corps hors index
  et les 282 `.meta` ont le même sha256 que dans `banc/nexus-captures-gem.sha256`. Seul le corps de `specs.4.8.gz` diffère,
  car l'index de rubygems.org a changé depuis le 11/12. Confiance moyenne : la spec `quick/` est servie telle que
  rubygems.org la donne (lu dans le comportement mesuré le 11/12, pas dans le Nexus).
- **N4-5, NX-2** : `specs.4.8.gz` dépasse 6 479 491 octets, puisque l'index ne fait que croître. Confiance moyenne. La taille
  exacte est N.
- **N4-6, BG-2b** : mêmes lignes qu'au 11/12. 3 `execve` (`env`, `gem`, `ruby`) ; connexions vers 127.0.0.1:18443
  seulement ; aucun `.rb` ouvert hors des dossiers de Ruby ; rien d'écrit hors de `GEM_SPEC_CACHE`, du dossier courant et de
  `/proc/self/task/<tid>/comm`. Confiance moyenne : le Ruby de l'hôte a changé avec la distribution.
- **N4-7, BG-9, durée** : médiane de 8 à 11 s par invocation (RG4-4 : 8,4 à 9,3 s hors réseau sous 4.0.18). Le passage
  entier prendrait de 25 à 40 min (31 min 35 s au 11/12). Confiance basse.
- **N4-8, retrait** : conteneur, volume et mot de passe absents à la fin.

**Si tout tient** : le comportement de `gem fetch` face au vrai Nexus vaut pour 4.0.18. Le reste nommé « phase 3 mesurée
en 3.6.7 seulement » est levé, sans changement de l'outil ni rejeu complet. Un écart sur N4-1 à N4-4 ou N4-6 arrête ici
pour lecture. Les captures `captures-gem-40` sont gardées jusqu'à la lecture, puis effacées : aucun banc ne les lit. Seul
leur manifeste est commité.

## Phase 3 sous rubygems 4.0, passage 1 (2026-12-18T16:13:32Z à 16:51:19Z, `banc/nexus_gem.sh` sur `222b7141`, journal `resultats/nexus-gem-40-1.txt`)

**Premier lancement, tué** : lancé à 15:35:21Z en tâche de fond de la session, il a été tué à la fermeture de la session ;
son dernier fichier est écrit à 15:38:42Z (heure du fichier, pas d'un relevé ; 13 invocations sur 86 de propshaft, toutes justes). Conteneur, volume, mot de passe et captures partielles ont été
effacés à la main. Le passage 1 a ensuite été lancé détaché (`setsid nohup`).

**Incident pendant le passage 1** : la résolution DNS du conteneur Nexus a échoué une fois. Journal de l'hôte, le 18/12 :
36 lignes de `pasta` (le réseau de podman sans root, processus du conteneur), toutes entre 16:25:45Z et 16:25:48Z, aucune
ailleurs dans le passage : « Flow 1 (UDP flow): Couldn't open flow specific socket: Address already in use », puis « Dropping
datagram with no flow TAP 192.168.1.100:59695 -> 169.254.1.1:53 » (et vers 192.168.121.201:53 et 192.168.1.254:53). Journal
du Nexus, recopié avant le retrait du conteneur :
- `2026-12-18 16:25:50,622+0000 INFO … Repository status for rubygems-proxy changed from AVAILABLE to AUTO_BLOCKED_UNAVAILABLE until 2026-12-18T16:26:30.620Z`
- `2026-12-18 16:25:50,622+0000 WARN … Exception java.net.UnknownHostException: rubygems.org: Try again checking remote for update, proxy repo rubygem…`
- `2026-12-18 16:26:31,301+0000 INFO … Repository status for rubygems-proxy changed from AUTO_BLOCKED_UNAVAILABLE to AVAILABLE`

La cause de l'échec de `pasta` n'est pas établie. Les quatre invocations en échec de propshaft finissent dans la fenêtre du
blocage, d'après l'heure de leur fichier `r` : `parallel` 2.1.0 à 16:25:50.765Z (un 502 sur sa spec `quick/`), `parser`
3.3.11.1 à 16:26:00Z, `pp` 0.6.4 à 16:26:12Z et `prettyprint` 0.2.0 à 16:26:22Z (un 404 sur leur spec `quick/`). Les trois
dernières ont aussi demandé les replis `latest_specs` et `prerelease_specs`, en 404.

| Code | Mesuré | Verdict |
|---|---|---|
| N4-1 | 179 codes 0 sur 183 ; 4 codes 2 (« Could not find a valid gem … bad response »), les quatre dans la fenêtre du blocage | **démentie** (cause : blocage du Nexus après l'échec DNS, hors de gem) |
| N4-2 | 159 sur 163 au sha256 de `CHECKSUMS` (propshaft 82 sur 86, arturo 77 sur 77) ; 179 sur 183 au nom et au sha256 de l'oracle ; plateformes 14 sur 14 (les 3 de propshaft, e46 à e48, sont réussies). Les 4 échecs n'écrivent aucun fichier | **démentie** pour les comptes, tenue pour chaque fichier écrit |
| N4-3 | une demande d'index par invocation partout (86, 77, 5, 6, 5 et 4) ; 200 partout sauf 1 × 502 et 9 × 404 dans la fenêtre ; `latest_specs` et `prerelease_specs` demandés seulement en repli après un 404, comme au 11/12 | **démentie** à la lettre, tenue sur les invocations réussies |
| N4-4 | 551 chemins égaux en sha256 ; `specs.4.8.gz` différent, comme prédit. Les autres écarts sont tous dans la fenêtre : specs `quick/` de `parser` et `pp` capturées en pages 404, `parallel` et les gems de ces trois-là absents, replis 404 en plus. `prettyprint` a été resservi en 200 pendant le passage arturo, et sa capture a été remplacée (même sha256 qu'en 3.6.7) | **non jugeable** (captures polluées par la fenêtre) |
| N4-5 | `specs.4.8.gz` : 6 492 578 octets (6 479 491 au 11/12) | **tenue** |
| N4-6 | e1 à e4 : 3 `execve` (`env`, `gem`, `ruby`) ; connexions vers 127.0.0.1:18443 seulement ; aucun `.rb` hors de Ruby ; écrits : la spec et l'index dans `GEM_SPEC_CACHE`, la gem dans le dossier courant, `/proc/self/task/<tid>/comm`. Mêmes lignes qu'au 11/12, aux numéros de fil près | **tenue** |
| N4-7 | médianes : propshaft 10,73 s, arturo 9,99 s, bg2b 10,90 s (dans la fourchette) ; kamal 16,58 s, gemspec 14,18 s, cache neuf 13,82 s (hors fourchette) ; maximum 34,86 s (premières gems de propshaft, Nexus froid) contre 12,47 s au 11/12 ; passage entier 37 min 47 s (dans la fourchette de 25 à 40 min) | **partagée** |
| N4-8 | conteneur, volume et mot de passe absents | **tenue** |

**Fait nouveau, un seul point de mesure** : quand l'amont tombe, ce Nexus se bloque de lui-même pendant 40 s. Pendant ce
blocage, il répond 404 sur ce qu'il n'a pas en cache et sert encore l'index qu'il a. `gem` rend alors « Could not find a
valid gem », en code 2, sans fichier. Le refus que closure en tirerait n'est pas mesuré (son libellé est N).

**Écart au cadrage** : le manifeste du passage 1 (`nexus-captures-gem-40.sha256`) **n'est pas commité**, car ses captures
contiennent des pages 404 de la fenêtre. Les captures de 3.6.7 sont intactes : `captures-gem` rend 564 OK sur 564 contre
`banc/nexus-captures-gem.sha256`, qui n'a pas changé (`git diff` vide).

**Suite, sans changer les prédictions** : passage 2 entier, détaché, dans un dossier et sous un nom de captures neufs
(`captures-gem-40b`). N4-1 à N4-8 restent celles du 15:34:53Z. Le reste nommé « phase 3 mesurée en 3.6.7 seulement » n'est
pas levé par le passage 1.

**Défaut du banc trouvé en passant** (pas une mesure de la phase 3) : le témoin X5 « redirige-absolue »
(`banc/konflux_mandataire.sh`:111) lance un second `mandataire_banc.py` en tâche de fond, dans l'espace de noms isolé, et ne
l'arrête jamais. Deux restaient en vie depuis les rejeux 40 et 41, sans écouter de port de l'hôte. Le rejeu 41 a été servi
par celui de son propre dossier (journal du 41). Ils ont été arrêtés le 18/12. La correction est à faire avec le prochain
changement de banc.

## Phase 3 sous rubygems 4.0, passage 2 (2026-12-18T16:54:06Z à 17:23:32Z, `banc/nexus_gem.sh` sur `8ade52dd`, journal `resultats/nexus-gem-40-2.txt`)

Lancé détaché, dans un dossier neuf, avec les captures sous `nexus/captures-gem-40b` (manifeste
`banc/nexus-captures-gem-40b.sha256`, commité). Prédictions inchangées (N4-1 à N4-8, 15:34:53Z). Aucune ligne de `pasta`
dans le journal de l'hôte pendant le passage.

| Code | Mesuré | Verdict |
|---|---|---|
| N4-1 | 183 invocations, toutes en code 0 | **tenue** |
| N4-2 | 163 sur 163 au sha256 de `CHECKSUMS` (propshaft 86, arturo 77) ; 183 sur 183 au nom et au sha256 de l'oracle ; plateformes 14 sur 14 (3 de propshaft, 5 de kamal, 6 de gemspec) | **tenue** |
| N4-3 | 200 partout ; une demande d'index par invocation (86, 77, 5, 6, 5 et 4) ; `latest_specs` et `prerelease_specs` jamais demandés ; une spec `quick/` de plus pour kamal et gemspec (celle de la gem pure), comme au 11/12. Les lignes de comptes du journal sont identiques à celles de `nexus-gem-1.txt` | **tenue** |
| N4-4 | mêmes 564 chemins que `banc/nexus-captures-gem.sha256` ; 563 sha256 égaux ; seul le corps de `specs.4.8.gz` diffère | **tenue** |
| N4-5 | `specs.4.8.gz` : 6 502 926 octets (6 479 491 au 11/12, 6 492 578 au passage 1) | **tenue** |
| N4-6 | e1 à e4 identiques aux lignes du 11/12, aux numéros de fil près (`diff` vide après normalisation) | **tenue** |
| N4-7 | médianes de 9,06 à 9,67 s selon les cas (max 18,26 s, première gem de propshaft) ; passage entier 29 min 26 s | **tenue** |
| N4-8 | conteneur, volume et mot de passe absents | **tenue** |

Après le passage (contrôle relancé après l'effacement de `captures-gem-40b`), `captures-gem` rend 564 OK sur 564 contre son manifeste, et `banc/nexus-captures-gem.sha256` n'a pas changé
(`git diff` vide). Les captures `captures-gem-40b` sont effacées : aucun banc ne les lit. Seul leur manifeste reste.

### Ce que la phase 3 sous 4.0 établit

Face au vrai Nexus 3.94.0 et à rubygems.org, `gem fetch` 4.0.18 se comporte comme 3.6.7 sur tout ce que la phase 3 mesure :
- mêmes demandes : un index, une spec `quick/` et la gem sous `gems/` ;
- mêmes fichiers, au sha256 de `CHECKSUMS` et de l'oracle ;
- mêmes plateformes ;
- mêmes traces BG-2b : rien lancé, rien joint hors du frontal, rien écrit hors du dossier courant et du cache.

La durée par invocation reste d'environ 9 à 10 s. Le reste nommé « phase 3 mesurée en rubygems 3.6.7 seulement » est levé
pour 4.0.18. Ce passage ne lance que `gem` : le chemin de closure sous 4.0 reste couvert par RP-3, RP-4 et le rejeu 41.

**Reste ouvert** :
- le fait nouveau du passage 1 : sous un blocage du Nexus, des 404 et un code 2 de `gem`, un seul point de mesure ; le
  refus de closure dans ce cas est N ;
- la cause de l'échec de `pasta` ;
- les identifiants face au vrai Nexus (le Nexus de banc est anonyme, comme au 11/12).
