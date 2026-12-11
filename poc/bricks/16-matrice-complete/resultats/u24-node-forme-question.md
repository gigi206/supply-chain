# Brique 16, Ubuntu 24.04 : forme de Node dans Zot et dans le chroot (question, préparée à sec)

Écrit le 11/12/2026, à partir de 10:05:39Z (`date -u`), après N3 passage 2 (P1 à P10 tenues, [résultat](u24-node-n3-predictions.md)). C'est l'inconnue 6 du [cadrage](u24-node-cadrage.md) : « l'archive entière (`npm` compris) ou le seul binaire `node` ». **Lecture locale seulement.**

## Ce qui est mesuré

- L'archive `node-v26.15.0-linux-x64.tar.xz` (34 798 980 octets) contient `bin/node`, `bin/npm`, `bin/npx`, `lib/node_modules/npm` (2 382 entrées), `include/node` (3 428 entrées), sans `corepack` (P4).
- `bin/node` **copié seul** suffit à `build.mjs`, sous les bibliothèques de l'hôte comme sous celles de noble (P9).
- Le verdict « À surveiller » ne couvre que `nodejs/node` et son binaire. npm est un autre projet, **non évalué** ([grille](verdict-u24-node-amont.md), portée).
- Seule l'**archive** porte une somme publiée et signée par l'amont (ligne du `SHASUMS256.txt.asc` vérifiée par `gpgv`, P2). Un binaire extrait n'a pas de somme amont propre.

## Ce que fait Go amont (modèle du cadrage)

- Zot reçoit l'archive telle quelle, comme artefact OCI ([`entree-go.sh`](../../07d-deb-go126/entree-go.sh), `oras push` de l'archive).
- `construire-builder` revérifie le sha256 de l'archive, l'extrait entière (`tar -xzf`) et ajoute `./usr/local/go` au tar du chroot (copie de la 16, lignes 135 à 188).

## Options

| Option | Zot (N4) | Chroot (N5) | Effet |
|---|---|---|---|
| **A. Archive dans Zot, binaire seul au chroot** | archive vérifiée, telle quelle | `bin/node` seul (sous `./usr/local/node/bin/node`, par exemple), extrait de l'archive revérifiée | la somme signée par l'amont reste vérifiable jusqu'au chroot ; npm n'entre pas dans le build ; `construire-builder` extrait un seul membre au lieu de tout l'arbre |
| B. Archive dans Zot, archive entière au chroot | idem | tout l'arbre, comme Go | calque exact de Go ; mais npm entre dans le chroot de build sans évaluation (à faire, ou à accepter comme écart à la portée du verdict) |
| C. Binaire seul dans Zot | `bin/node` extrait | `bin/node` | plus petit ; mais le lien avec la somme signée de l'amont se perd au premier maillon : il faudrait consigner l'extraction comme une étape de plus |

**Recommandation : A.** C'est la seule option qui garde à la fois la somme signée de l'amont vérifiable jusqu'au chroot et npm hors du build, et P9 a mesuré que `bin/node` seul suffit.

## Ce qui n'est pas mesuré

- **`xz` dans l'image de `construire-builder`** : l'archive de Node est en `.tar.xz`, celle de Go en `.tar.gz`. Que l'image de la tâche sache extraire du `xz` n'est pas lu ; ce sera vu en N5 (lecture de l'image, puis pod d'essai), pour A comme pour B.
- L'emplacement exact dans le chroot et le chemin dans `debian/rules` : fixés en N5.

## Effet de la réponse

La réponse fixe ce que publie N4 (Zot, accord nommé à part, après prédictions) et ce qu'ajoute N5. Elle n'écrit rien dans Zot et ne touche pas au cluster.

## Relectures

- Recommandation à relire par le conseiller avant la question.
