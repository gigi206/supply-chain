# Brique 16, Ubuntu 24.04 : cadrage de Node amont dans le chroot de noble (à sec)

Écrit le 10/12/2026, à partir de 23:02:37Z (`date -u`), sur la sortie « Node amont (Reco.) » (réponse à 22:56:47Z, [`u24-sortie-question.md`](u24-sortie-question.md)). **Lecture locale seulement** : aucune requête, aucun lancement, ni `kubectl`, ni VM, ni Zot. La cible Ubuntu 24.04 reste **suspendue** jusqu'à la fin de ce chantier.

## Pourquoi

La seule source `nodejs` de noble est « Risqué → interdit » (doc 04, additif de la ligne 155). Le deb de la 16 exécute nodejs à la construction : `cd web && node build.mjs` ([`debian/rules`](../debian12/packaging/debian/rules), ligne 18). Il faut donc un Node d'une ligne maintenue dans le chroot de noble, sans paquet d'Ubuntu.

## Ce qui est déjà lu (sans réseau)

- **Ce que fait `build.mjs`** ([`poc/sample-app/web/build.mjs`](../../../sample-app/web/build.mjs)) : il copie `marked.umd.js` depuis `node_modules`, puis écrit `dist/index.html` en remplaçant `__README__` par `JSON.stringify` du README. Il n'emploie que `node:fs`, `node:path` et `node:module` (`createRequire`), sans dépendance native ni réseau. **Prédiction, à mesurer** : `web/dist` est identique octet pour octet quelle que soit la ligne de Node, donc le binaire Go aussi. Aucun `dist` de trixie n'est archivé : le témoin sera le **binaire** au banc de D (pour bookworm, binaire égal à celui de trixie, mesuré).
- **La voie de Go amont, à calquer** (briques 07d et 16) :
  - l'archive est vérifiée sur l'hôte (sha256 publié par l'amont, puis signature `.asc` par `gpgv` sur une clé épinglée) et publiée dans Zot comme artefact OCI sous `entrees/builders/go` ([`entree-go.sh`](../../07d-deb-go126/entree-go.sh)) ;
  - la pipeline du constructeur fixe le digest de l'artefact et le sha256 de l'archive ([`builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml), lignes 236 à 240 et 475) ;
  - `construire-builder` revérifie le sha256, puis ajoute `./usr/local/go` au tar du chroot, propriétaire 0, triée, `mtime` 0 ([`construire-builder.signee.yaml`](../auto-amorcage/taches/construire-builder.signee.yaml), lignes 93 à 98 et 137 à 140) ;
  - le paquet trouve Go par `PATH := /usr/local/go/bin:$(PATH)`, **hors `Build-Depends`** ([`debian/rules`](../debian12/packaging/debian/rules), ligne 5).
- **Ce qui change dans le paquet de noble** : `Build-Depends: debhelper-compat (= 13), nodejs` ([`debian/control`](../debian12/packaging/debian/control), ligne 5) perd `nodejs`, et `debian/rules` gagne le chemin de Node. Le dessin ne prévoyait qu'un `debian/changelog` propre ([`u24-dessin.md`](u24-dessin.md), ligne 50) : c'est un **écart au dessin**, à consigner.
- **Où nodejs entre pour bookworm** : pas dans le chroot (absent de [`chroot-bookworm.txt`](../debian12/chroot-bookworm.txt) ; « pas un paquet du chroot », [`verdict-d12.md`](verdict-d12.md)), mais dans le **verrou du deb** (L2, [`verrou-deb.txt`](../debian12/verrou-deb.txt), 2 lignes) et donc dans la **fermeture** (P). Pour noble, ce sont donc **L2 et P** qui perdent nodejs et ses dépendances, pas L1. L'ouverture de `prefetch-deb` à `universe` venait de nodejs côté deb ([`u24-releve-predictions.md`](u24-releve-predictions.md), ligne 183) : côté deb, elle pourrait ne plus servir (à mesurer en L2) ; côté racine, `universe` reste requis par mmdebstrap.
- **Node.js au doc 04** : aucune entrée pour le projet amont (seulement nodejs 18 de Debian, ligne 153, et nodejs de noble, ligne 155).

## Ce qui n'est pas lu (inconnues)

1. Les lignes de Node maintenues au 10/12/2026 et leurs dates de fin (pas de mémoire : à relever).
2. La forme des signatures de nodejs.org (fichier de sommes signé, clés des publieurs, ancrage de ces clés par un second canal).
3. La santé du projet au sens du doc 04 (Scorecard de `nodejs/node`, avis de sécurité, contributeurs et employeurs).
4. La taille de l'archive et ce qu'elle contient (binaire lié dynamiquement ou non, `npm` inclus).
5. Si le binaire de Node d'amont tourne sur la glibc de noble (Go amont est statique, mesuré pour bookworm ; Node ne l'est probablement pas). Mesure prévue en N3, sans réseau : bibliothèques `NEEDED` (`readelf -d`) comparées aux index de noble du cache `16/u24`, **gardé** pour cela.
6. Ce qu'on ajoute au chroot : l'archive entière (`npm` compris) ou le seul binaire `node`. À trancher en N3, après lecture du contenu.

## Critère de choix de la ligne (écrit avant tout relevé)

Parmi les lignes de Node que l'amont déclare maintenues à la date du relevé : une ligne **LTS** (Active ou Maintenance), avec au moins une release dans les 6 derniers mois (doc 04, §1), dont l'archive pour linux-x64 est accompagnée d'un fichier de sommes **signé**. S'il en reste plusieurs, celle dont la fin de vie déclarée est **la plus lointaine**. Le relevé N1 applique ce critère ; **le choix revient au propriétaire**, dans la question de N2 (verdict et ligne ensemble, ou en deux envois si la recommandation de l'une dépend de l'autre).

## Jalons proposés

| Jalon | Contenu | Accord |
|---|---|---|
| **N1** | Relevé réseau : liste des versions et lignes, fichier de sommes et sa signature pour la version candidate, clés des publieurs, Scorecard de `nodejs/node`. Hôtes à nommer dans les prédictions. Aucune archive téléchargée | nommé (hôtes) |
| **N2** | Verdict de Node.js amont au doc 04 (question), grille relue avant | réponse |
| **N3** | Téléchargement de l'archive de la ligne choisie en N2, vérification sha256 et signature ; sur l'hôte, sans réseau : liaison (`readelf`), contenu, puis `build.mjs` sur la source de sample-app, `dist` comparé à celui de la cible trixie | nommé (téléchargement) |
| **N4** | Publication de l'archive dans Zot sous `entrees/builders/node`, sur le modèle d'`entree-go.sh` (définitif : rien ne s'efface dans Zot) | nommé (écriture Zot) |
| **N5** | Paquet de noble (control et rules) et variante de `construire-builder` qui ajoute Node au chroot ; ces changements entrent dans les jalons T et D du dessin, qui reprennent ensuite (I, L1, BE1, T, B, L2, P, D, Q, S, RV) | à l'intérieur de T et D |

**Points où Go amont est câblé** (grep local de `go-archive`, `go-sha256`, `builders/go` et `/usr/local/go`, hors `resultats/`), donc à doubler pour Node ou à lire :

- 16 : [`debian12/taches/construire-builder.signee.yaml`](../debian12/taches/construire-builder.signee.yaml), [`debian12/pipelines/builder-sbuild.signee.yaml`](../debian12/pipelines/builder-sbuild.signee.yaml), leurs sources non signées, et les scripts [`d12-t.sh`](../d12-t.sh), [`d12-t2.sh`](../d12-t2.sh), [`d12-rv-racine-vm.sh`](../d12-rv-racine-vm.sh) (ajout de Go au chroot **dans la VM** de rejeu, ligne 36), [`d12-rv-releve-vm.sh`](../d12-rv-releve-vm.sh) ;
- 07d : `preparer-builder` ([`preparer-builder.signee.yaml`](../../07d-deb-go126/builder/preparer-builder.signee.yaml) : **un seul** paramètre `go-archive`, ligne 9 ; le reste **non lu**) ; `construire-builder` exige **un seul objet** dans le workspace `go` (ligne 95 de la copie de la 16) ;
- rejeu : [`06-deb-sbuild/rejeu/rebuild_deb.sh`](../../06-deb-sbuild/rejeu/rebuild_deb.sh), [`07d-deb-go126/rejeu/rebuild_deb.sh`](../../07d-deb-go126/rejeu/rebuild_deb.sh), [`10-independent-replay/outils/rebuild.sh`](../../10-independent-replay/outils/rebuild.sh) (ligne 52 : `/usr/local/go` copié dans le contexte) : **non lus** pour Node ;
- politique de la porte : aucune occurrence trouvée par ce grep ; **non lue** pour Node.

**Prix** : T et D portent un workspace, une tâche (`preparer-builder` ou une variante) et des lignes de plus. Toute tâche touchée demande un **pod d'essai** et un **`--dry-run=server`** (processus allégé). RV doit recevoir l'archive de Node dans la VM et l'ajouter au chroot, comme Go. L2 et P perdent nodejs. Le reste (I, L1, BE1, B, Q, S) ne change pas, d'après le dessin.

## Estimation et budget

- **Estimation** (pas une mesure, **sans appui mesuré**) : N1 à N4 en **environ 4 h** de session, préparation, relectures et consignation comprises ; N5 noyé dans T et D, qui gagnent des tâches à essayer. La durée de l'entrée de Go amont à la 07d n'est pas lue (seuls les journaux de passage sont datés : [`entree-go-local.log`](../../07d-deb-go126/resultats/entree-go-local.log), 16:10:12Z le 26/11) ; `entree-go.sh` (76 lignes) se calque.
- **Budget proposé par la session (à confirmer par le propriétaire) : dans la 16.** Ce chantier sert le seuil de la 16 (ubuntu-24.04) et rien d'autre. La règle des 2× de la 16 s'applique. Le chantier de [`q-amorce-trixie.md`](q-amorce-trixie.md) avait été mis à part parce qu'il touchait plusieurs briques (06, 07d, 08, 09) ; ce n'est pas le cas ici.

## Remarque, non proposée

`build.mjs` ne fait que copier deux fichiers et remplacer une chaîne. Une construction de `web/dist` sans Node serait donc concevable. Son effet sur les autres cibles n'est **pas évalué**, et elle n'est pas proposée : elle est écrite pour que le choix reste visible, sans rouvrir la réponse « Node amont ».

## Suite

Une fois ce cadrage relu : les prédictions de N1, à sec, avec les hôtes nommés ; puis la question de lancement de N1.

## Reprise de la cible (11/12)

Après N4 ([résultat](u24-node-n4-predictions.md)), question « Reprendre la cible Ubuntu 24.04 (N5 puis I, L1, T…) ? » posée à 2026-12-11T10:54:14Z ; réponse « **Reprendre (Reco.)** », verbatim, à 10:54:28Z. La cible Ubuntu 24.04 n'est plus suspendue. La réponse ne vaut que la préparation à sec : chaque jalon garde son accord nommé. La suite reprend au jalon I du [dessin](u24-dessin.md) ; N5 entre dans T et D.

## Relectures

- Relecture du conseiller faite **après** le commit `aeff7919`. Retouches faites ensuite : nodejs sort de L2 et P (pas de L1) ; `universe` côté deb et côté racine ; points câblés de Go listés par grep, avec ce qui n'est pas lu ; pod d'essai et `--dry-run=server` ; RV dans la VM ; critère de choix de la ligne, choix au propriétaire ; estimation dite sans appui mesuré ; témoin du binaire au banc de D ; `NEEDED` contre le cache `16/u24` ; budget dit proposé ; remarque sans Node ramenée à « non évaluée ».
- **Ces retouches ne sont pas relues** par le conseiller.
