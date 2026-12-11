# Brique 16, Ubuntu 24.04 : forme de Node dans Zot et dans le chroot (question, préparée à sec)

Écrit le 11/12/2026, à partir de 10:05:39Z (`date -u`), après N3 passage 2 (P1 à P10 tenues, [résultat](u24-node-n3-predictions.md)). C'est l'inconnue 6 du [cadrage](u24-node-cadrage.md) : « l'archive entière (`npm` compris) ou le seul binaire `node` ». **Lecture locale seulement.**

## Ce qui est mesuré

- L'archive `node-v26.15.0-linux-x64.tar.xz` (34 798 980 octets) contient `bin/node`, `bin/npm`, `bin/npx`, `lib/node_modules/npm` (2 382 entrées), `include/node` (3 428 entrées), sans `corepack` (P4).
- `bin/node` **copié seul** suffit à `build.mjs`, sous les bibliothèques de l'hôte comme sous celles de noble (P9).
- Le verdict « À surveiller » ne couvre que `nodejs/node` et son binaire. npm est un autre projet, **non évalué** ([grille](verdict-u24-node-amont.md), portée).
- Seules les **archives** portent une somme publiée et signée par l'amont : le texte vérifié de `SHASUMS256.txt.asc` compte 4 lignes `linux-x64`, toutes des archives (`.tar.xz` et `.tar.gz`, glibc et musl), et **aucune** pour un binaire `node` seul (lu le 11/12 dans le passage `lecture.1QlyYy`).
- Le binaire extrait `bin/node` : 152 966 624 octets, sha256 `8d6c23efd53826dd23137d83c44b504c0909357067947bfc3245513ad42027c6` (lu le 11/12 dans le même passage). Sous A, c'est le **témoin** du chroot en N5 et en RV : la somme signée couvre l'archive jusqu'à son extraction, ce témoin couvre la suite.

## Ce que fait Go amont (modèle du cadrage)

- Zot reçoit l'archive telle quelle, comme artefact OCI ([`entree-go.sh`](../../07d-deb-go126/entree-go.sh), `oras push` de l'archive).
- `construire-builder` revérifie le sha256 de l'archive, l'extrait entière (`tar -xzf`) et ajoute `./usr/local/go` au tar du chroot (copie de la 16, lignes 135 à 188).

## Options

| Option | Zot (N4) | Chroot (N5) | Effet |
|---|---|---|---|
| **A. Archive dans Zot, binaire seul au chroot** | archive vérifiée, telle quelle | `bin/node` seul (sous `./usr/local/node/bin/node`, par exemple), extrait de l'archive revérifiée | la somme signée par l'amont couvre l'archive jusqu'à l'extraction, puis le sha256 de `bin/node` sert de témoin ; npm n'entre pas dans le build ; `construire-builder` extrait un seul membre au lieu de tout l'arbre |
| B. Archive dans Zot, archive entière au chroot | idem | tout l'arbre, comme Go | calque exact de Go ; mais npm entre dans le chroot de build sans évaluation (à faire, ou à accepter comme écart à la portée du verdict) |
| C. Binaire seul dans Zot | `bin/node` extrait | `bin/node` | l'amont ne publie aucune somme pour le binaire seul : le lien avec la somme signée se perd dès Zot, et l'extraction devient une étape à consigner à part |

**Recommandation : A.** C'est la seule option qui garde à la fois la somme signée de l'amont vérifiable jusqu'à l'extraction (puis un témoin mesuré) et npm hors du build, et P9 a mesuré que `bin/node` seul suffit.

## Ce qui n'est pas mesuré

- **`xz` dans l'image de `construire-builder`** : l'archive de Node est en `.tar.xz`, celle de Go en `.tar.gz`. La tâche ne fait que hacher des `Packages.xz` (copie de la 16, lignes 100 et 116), sans les décompresser : extraire du `xz` n'y est **pas mesuré**. Ce sera vu en N5 (lecture de l'image, puis pod d'essai), pour A comme pour B. Repli connu sans mesure : l'amont publie aussi `node-v26.15.0-linux-x64.tar.gz`, avec une somme dans le même fichier signé (non téléchargée).
- **`libatomic1` dans le chroot de noble** : attendu par la chaîne de dépendances, mesuré en L1 ; vaut pour les trois options, ne les départage pas.
- **RV** : la VM de rejeu devra faire la même extraction (A) ou la même copie (B) que `construire-builder`.
- L'emplacement exact dans le chroot et le chemin dans `debian/rules` : fixés en N5.

## Effet de la réponse

La réponse fixe ce que publie N4 (Zot, accord nommé à part, après prédictions) et ce qu'ajoute N5. Elle n'écrit rien dans Zot et ne touche pas au cluster.

## Réponse

« A (Reco.) », verbatim, réponse reçue à 2026-12-11T10:09:05Z (question posée à 10:08:30Z) : N4 publiera l'archive vérifiée telle quelle dans Zot ; N5 n'ajoutera au chroot que `bin/node`, avec son sha256 comme témoin. Suite : prédictions de N4, à sec, puis accord nommé pour l'écriture dans Zot.

## Erratum (11/12, prédictions de N4)

- « extraire du `xz` n'y est **pas mesuré** » : la présence est **lue**. `xz-utils` 5.8.1-1+deb13u1 figure dans la couche racine de la graine `sbuild-debian13@627a3614`, image de la tâche ([`e0-paquets.log`](../auto-amorcage/e0-paquets.log), ligne 14). Seule l'extraction dans le pod reste à mesurer, en N5. La réponse « A (Reco.) » n'en dépendait pas.

- **Erratum de l'erratum (11/12, jalon I)** : la lecture de `xz-utils` dans la graine `627a3614` vaut pour la tâche **bookworm**. Sous la forme A de l'amorce (« Garder ubuntu:24.04 (A) »), la variante **noble** de `construire-builder` tourne dans l'image `ubuntu:24.04`, pas dans la graine ([dessin](u24-dessin.md)). Pour noble, la présence de `xz` n'est **pas mesurée** : c'est I5 du [jalon I](u24-i-predictions.md).

## Relectures

- Relecture du conseiller faite **après** le commit `4e7b19ec`, avant la question. Retouches faites ensuite : aucune somme amont pour un binaire seul (lu) ; sha256 de `bin/node` comme témoin ; « jusqu'à l'extraction » ; `xz` non mesuré dans la tâche, repli `.tar.gz` ; `libatomic1` en L1 ; RV.
- **Ces retouches ne sont pas relues** par le conseiller.
