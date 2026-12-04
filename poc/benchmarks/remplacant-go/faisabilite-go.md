# Remplaçant de Hermeto : peut-on tenir tous les types en Go ? Verdict avant le code

**Écrit** à partir de 2026-12-04T00:14:05Z (`date -u`), sur la demande du propriétaire : « vérifie avant que tu peux tenir tous les langages en go, si ce n'est pas le cas vérifie en python ; si c'est le cas tu codes tout sans t'arrêter en go ». Relu par le conseiller avant écriture.

**Méthode** : `fermer.py` et ses lecteurs (`verrous/`, 3 071 lignes au gel `2c396824`) lus en entier ; pour chaque chose qu'ils utilisent, l'équivalent Go cherché dans la bibliothèque standard de go 1.24.7, ou noté « à écrire ». Sondes lancées (journal : ce fichier, section 3). Ce qui n'est pas sondé ici sera tranché par le banc différentiel (section 4), pas par la lecture.

## 1. Verdict

**Oui, sous trois conditions écrites ci-dessous.** Aucun type de `fermer.py` ne demande une chose que Go ne sait pas faire. Python n'est donc pas à vérifier en repli. Trois choses ne sont pas dans la bibliothèque standard de Go et seront **écrites** dans l'outil, ou refusées :

1. **TOML** (Cargo.lock, uv.lock, poetry.lock, pyproject.toml) : un lecteur strict, comme `yaml_strict` : il lit ce qu'écrivent cargo, uv et poetry, et refuse le reste. Le cache de modules du poste n'a que les `.mod` de `BurntSushi/toml` et `pelletier/go-toml/v2` : une bibliothèque demanderait un téléchargement. Écart possible avec `tomllib` (qui lit tout TOML 1.0) : il sera mesuré sur le corpus.
2. **xz** (`.tar.xz` dans `locks_dans`, archives source Python qui embarquent un Cargo.lock) : aucun décodeur xz dans la bibliothèque standard. Cas refusé avec sa raison (« xz non lu ») : **écart connu** avec l'oracle, à lever par une bibliothèque si le propriétaire l'admet. Aucun `.tar.xz` de ce genre dans les corpus du banc (une seule archive `.tar.xz` dans le cache, hors fermeture : gettext du store Nix).
3. **git** : comme `fermer.py`, l'outil lance `/usr/bin/git` (chemin absolu, sans configuration du poste) pour rapatrier un commit, et relit chaque objet lui-même. « Un seul binaire » vaut donc sauf pour les dépendances git, comme aujourd'hui.

**Zéro dépendance tierce** : l'outil n'a que la bibliothèque standard de Go. Cela règle la « fermeture propre à l'outil » (section 6 de l'état en vigueur) : rien à télécharger pour le construire. `cyclonedx-go` et `packageurl-go`, admis par le propriétaire, ne sont pas pris : ils changeraient l'ordre et l'échappement des champs, et donc la parité avec l'oracle.

## 2. Type par type

| Type | Ce que lit `fermer.py` | En Go | À écrire |
|---|---|---|---|
| gomod | go.mod, go.sum, go.work, vendor/modules.txt (texte) ; h1 (zip, sha256, base64) | `archive/zip`, `crypto/sha256`, `encoding/base64` | lecteurs de texte |
| npm | package-lock.json (JSON) ; SRI | `encoding/json` (jetons) | **JSON ordonné qui refuse les clés en double** (`encoding/json` les accepte : testé le 04/12) |
| pnpm, yarn 4 | YAML | rien en standard | **port de `yaml_strict`** (281 lignes) |
| yarn 1 | texte | `regexp` | — |
| cargo, uv, poetry | TOML | rien en standard | **TOML strict** (condition 1) |
| pip, pipfile | texte ; JSON | `regexp`, JSON ordonné | — |
| bundler | texte | `regexp` | — |
| Maven | lockfile.json (JSON), artifacts.lock.yaml (YAML) | JSON et YAML ci-dessus | — |
| Gradle | verification-metadata.xml, `.module` (JSON) | `encoding/xml` | refus de DTD (comme l'oracle) |
| NuGet | packages.lock.json ; zip retouché sans signature | `encoding/binary` | — |
| composer | JSON ; `git archive` | `os/exec` | — |
| conan | conan.lock (JSON), manifeste, tgz, md5 | `archive/tar`, `compress/gzip`, `crypto/md5` | — |
| meson, sous-modules | INI (`configparser` strict) | rien en standard | **lecteur INI strict** |
| CMake | texte, regex avec renvoi `\1` | `regexp` (RE2 : sans renvoi) | analyse à la main |
| generic | artifacts.lock.yaml | YAML ci-dessus | — |
| git | `/usr/bin/git`, objets recalculés (sha1), dépôt nu en tar USTAR, deflate « stocké » | `os/exec`, `crypto/sha1`, `hash/adler32` | **écrivain tar USTAR à la main** (sonde 3 : le tar de Go diffère de celui de Python) |
| rpm | **pas de lecteur dans `fermer.py`** | YAML, sha256 | lecteur neuf, **sans oracle** ; question 4 ouverte |

Empreintes : md5, sha1, sha224, sha256, sha384, sha512 et **sha3** sont en standard depuis go 1.24 (`crypto/sha3`, sondé). bzip2 : décodeur en standard.

## 3. Sondes (2026-12-04T00:14Z, go 1.24.7 par `mise x go@1.24.7`)

| Sonde | Résultat | Conséquence |
|---|---|---|
| `regexp` : `\n(?=\S)` | refusé (pas d'anticipation) | `references` (Gemfile.lock) découpé à la main |
| `regexp` : `#\[(=*)\[.*?\]\1\]` | refusé (pas de renvoi) | commentaires CMake retirés à la main |
| `\s` sur U+00A0, `\w` sur « é » | Go : faux, faux ; Python : vrai, vrai | classes écrites en clair là où l'oracle dépend d'Unicode ; écarts éventuels au banc |
| `crypto/sha3` | présent, sha3-256("") juste | — |
| tar d'un dossier et d'un fichier | Go : 2 560 octets ; Python : 10 240 octets, « / » ajouté au dossier | écrivain USTAR à la main, égal octet pour octet à `tarfile` (à vérifier par un essai) |

## 4. Ce qui dépend du langage, et ce qui n'en dépend pas

**Dépend du langage, vérifié par le banc différentiel** : un script Python neuf, hors de `fermetures/` (gel tenu), appelle `verrous.LECTEURS` sur chaque verrou des corpus et écrit entrées ou refus en JSON ; le binaire Go a une sous-commande qui écrit la même forme. Un lecteur Go est fait quand l'écart est nul ; tout écart restant est dit.

**Ne dépend pas du langage** :
- **rpm** : aucun oracle ; question 4 ouverte.
- **Pièce S** : les cases « N » (arêtes de bundler, Maven et gomod) sont lues dans le corpus avant d'être promises. Les licences de Go restent absentes : aucune n'est déclarée.
- **Pièce E** : aucun oracle dans l'outil. Elle est vérifiée par des cas écrits à la main, et le bilan le dira.

## 5. Choix par défaut pour les questions ouvertes 2 à 9, à confirmer par le propriétaire

Le comportement de l'oracle est repris partout. Rien n'est lancé hors de git. yarn 4 passe par le registre, avec une preuve différée. Ce que le verrou ne porte pas est refusé, ou complété par le complément relu. rpm est lu (lecteur neuf), sans oracle. Tous ces choix sont **à confirmer** : aucun ne tranche une question à la place du propriétaire.


**Additif du 2026-12-04T10:37:37Z** : la condition « xz refusé » est levée par un décodeur xz/LZMA2 écrit à la main (`fermeture/internal/xz`), égal à `xz -dc` sur 324 fichiers réels et 66 combinaisons d'options ; il sert aux `.tar.xz` des sources Python et aux paquets Debian ([verdicts-suite.md](verdicts-suite.md)).
