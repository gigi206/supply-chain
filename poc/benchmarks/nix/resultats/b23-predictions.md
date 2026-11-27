# Jalon B23 : contenu de l'archive de release de traefik, et sources de configuration (prédictions)

Écrites le 27/11/2026, à partir de 20:08:18Z, avant tout téléchargement de l'archive. Suite de B22, sur « Continue ».

**Pourquoi ce jalon :** la forme livrée de traefik reste le choix du propriétaire. B21 a décrit la forme 2 (archive de release telle quelle, recette de nixpkgs) d'après le seul commentaire de la recette. B23 mesure ce que l'archive contient, sans rien décider ni rien construire. En complément, B23 vérifie sur l'image de B22 la règle « une seule source de configuration », que B22 n'a fait que lire dans le code.

## Ce que dit la recette et le flux de release (lu avant mesure)

- **Recette de nixpkgs** (`pkgs/by-name/tr/traefik/package.nix`, révision `0dc498bf`) : `fetchzip` de `traefik-v3.7.16.src.tar.gz`, `hash = sha256-gEVtpTABX8SN0ffWp9k4LXRm5mftuiDgDEDsFYSKE7U=` (empreinte du contenu dépaqueté), `stripRoot = false`.
- **API de GitHub, fichiers de la release `v3.7.16`** : 20 fichiers, aucun dont le nom évoque une signature, un certificat, un SBOM ou une attestation. GitHub annonce pour l'archive 14 504 255 octets et `sha256:3143af8f5e5e6244…`.
- **Flux `.github/workflows/release.yaml`** au commit `af6d927c` :
  - le job `build-webui` (`template-webui.yaml`) installe sans version épinglée `corepack` et `@aikidosec/safe-chain` par `npm i -g`, puis lance `yarn install`, `yarn tsc`, `yarn lint` et `yarn build`, et empaquette `./webui/static/` ;
  - le job `release` extrait cet empaquetage par-dessus un nouveau checkout du dépôt ;
  - il concatène les fichiers de sommes des binaires dans `traefik_v3.7.16_checksums.txt`, **puis seulement** crée l'archive par `tar cfz … --exclude-vcs --exclude .idea --exclude .github --exclude dist .` ;
  - aucun `go generate` n'a lieu dans ce job avant l'archive.
- **`vite.config.ts`** : `emptyOutDir: true`, `outDir: './static'`.

## Mesures prévues

[b23-archive.sh](../b23-archive.sh), puis [b23-config.sh](../b23-config.sh). Le banc est `~/.cache/supply-chain-poc/nix-b23`, effacé à la fin. Rien n'est exécuté depuis l'archive, rien n'est construit. Seul podman sans root sert, sur 127.0.0.1, avec l'image du store `nix-b22`.

## Prédictions : l'archive (A)

| N° | Prédiction | Mesure |
|---|---|---|
| A1 | L'archive téléchargée a le sha256 annoncé par GitHub (`3143af8f…`) | `b23-archive.log` |
| A2 | Dépaquetée, son contenu a le NAR `sha256-gEVtpTAB…` de nixpkgs | idem |
| A3 | `traefik_v3.7.16_checksums.txt` ne liste **pas** l'archive de sources, puisqu'elle est créée après lui | idem |
| A4 | GitHub ne connaît aucune attestation pour le sha256 de l'archive (l'API des attestations ne rend rien) | idem |
| A5 | Comparée au commit `af6d927c` (source de B21), l'archive : (a) n'a pas `.github` ; (b) a en plus des fichiers sous `webui/static` ; (c) n'a **aucune autre différence**, ni fichier ajouté, ni fichier retiré, ni contenu changé. Chaque chemin différent est listé | idem |
| A6 | `go.mod` et `go.sum` sont identiques octet pour octet au commit (le `vendorHash` de B21, égal à celui de nixpkgs, le laissait attendre) | idem |
| A7 | `webui/src`, `webui/package.json` et `webui/yarn.lock` sont dans l'archive | idem |
| A8 | `webui/static` contient `index.html`, des JS, des CSS, des images et des polices. Le fichier d'avertissement reste présent, puisque le checkout le porte et que l'extraction ne retire rien. Je ne prédis ni le nombre de fichiers, ni les octets, ni la présence de cartes de sources (`.map`) : à mesurer | idem |
| A9 | `webui/static` ne contient aucun fichier ELF, PE, Mach-O ni wasm (lecture des octets magiques, pas des extensions) | idem |

**Limite écrite d'avance :** A5 à A9 montrent ce que l'archive contient. Ils ne montrent pas que le JS de `webui/static` correspond aux sources de `webui/src`. Le montrer demanderait de reconstruire l'interface, donc la graine Rust retirée en B15.

## Prédictions : sources de configuration sur l'image de B22 (S)

Lu dans `pkg/cli/loader_file.go` et `loader_env.go` au commit `af6d927c` :
- le chargeur de fichier cherche `/etc/traefik/traefik`, `$XDG_CONFIG_HOME/traefik`, `$HOME/.config/traefik` puis `./traefik`, en `toml`, `yaml` ou `yml` ;
- il rend « fait » dès qu'il en trouve un.

Chaque cas est un conteneur durci comme en B22 (lecture seule, `--cap-drop=ALL`, no-new-privileges, ports sur 127.0.0.1).

| N° | Cas | Prédiction |
|---|---|---|
| S1 | Fichier monté en `/etc/traefik/traefik.yml` (point d'entrée `web` sur `:8000`, `ping` sur `web`), plus le drapeau `--entryPoints.web.address=:8003` | Le journal dit « Configuration loaded from file: /etc/traefik/traefik.yml ». `/ping` répond 200 sur `:8000`, et rien n'écoute sur `:8003` : **le drapeau est ignoré** |
| S2 | Drapeaux `--api.insecure=true` et points d'entrée sur `:8000` et `:8002`, plus la variable `TRAEFIK_API_DASHBOARD=false` | Le journal dit « Configuration loaded from flags ». `/dashboard/` répond **500**, comme en B21 sans `api.dashboard=false` : **la variable est ignorée** |
| S3 | Variables seules, sans argument : `TRAEFIK_ENTRYPOINTS_WEB_ADDRESS=:8000`, `TRAEFIK_ENTRYPOINTS_TRAEFIK_ADDRESS=:8002`, `TRAEFIK_API_INSECURE=true`, `TRAEFIK_API_DASHBOARD=false` | « Configuration loaded from environment variables ». `/api/version` répond 200 et `/dashboard/` répond 404 |
| S4 | Fichier monté en `/traefik.yml` (répertoire de travail `/` de l'image), sans argument | Il est trouvé par `./traefik` : le journal nomme ce fichier, et `/ping` répond 200 sur `:8000`. Si le montage d'un fichier à la racine d'un système de fichiers en lecture seule échoue, c'est noté tel quel |
| S5 | Nettoyage | 0 conteneur et 0 image restants |

**Ce que S1 à S4 trancheront :** si S1 et S4 se vérifient, « aucune configuration intégrée » est une propriété utile de l'image. Un seul fichier à l'un de ces chemins ferait taire tous les drapeaux du déploiement.

## Additif du 27/11/2026, 20:13:25Z : trois mesures complémentaires (avant de les lancer)

Après le premier passage, le conseiller relève ceci :
- **S1 :** le drapeau et le fichier y fixaient la même clé. Le cas montre donc que le fichier l'emporte en cas de conflit, mais pas que tous les drapeaux sont ignorés.
- **Les 26 fichiers de l'archive :** beaucoup portent des noms qui existent aussi sous `webui/public` au commit.
- **La cause donnée pour A5** (`--exclude-vcs`) n'est pas vérifiée.

Script : [b23-complement.sh](../b23-complement.sh).

| N° | Prédiction |
|---|---|
| S1b | Même fichier en `/etc/traefik/traefik.yml`, plus des drapeaux sur des clés que le fichier ne fixe pas (`--api.insecure=true --entryPoints.traefik.address=:8002`). `/ping` répond 200 sur `:8000`, et `/api/version` ne répond pas sur `:8002` (code 000) : **ces drapeaux aussi sont ignorés** |
| P1 | Parmi les 26 fichiers de `webui/static` absents du commit, tous ont un double identique, octet pour octet, sous `webui/public` au commit, sauf `index.html` et les fichiers de `assets/`. Les 3 JS sont nommés |
| X1 | GNU tar 1.35 de l'hôte, avec `--exclude-vcs`, retire d'un arbre témoin `.git/`, `.gitignore` et `.gitattributes`, à la racine comme en sous-dossier. C'est l'hôte, pas le runner de GitHub : sa version de tar n'est pas connue |

**Ce que B23 ne fait pas :** ni construction de la forme 2, ni publication, ni signature, ni pod sur le cluster. L'écart d'un chemin substitué (88/89 en B21, 106/107 en B22) reste inexpliqué ; il n'est pas traité ici.
