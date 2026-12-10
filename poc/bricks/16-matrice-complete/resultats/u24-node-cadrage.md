# Brique 16, Ubuntu 24.04 : cadrage de Node amont dans le chroot de noble (à sec)

Écrit le 10/12/2026, à partir de 23:02:37Z (`date -u`), sur la sortie « Node amont (Reco.) » (réponse à 22:56:47Z, [`u24-sortie-question.md`](u24-sortie-question.md)). **Lecture locale seulement** : aucune requête, aucun lancement, ni `kubectl`, ni VM, ni Zot. La cible Ubuntu 24.04 reste **suspendue** jusqu'à la fin de ce chantier.

## Pourquoi

La seule source `nodejs` de noble est « Risqué → interdit » (doc 04, additif de la ligne 155). Le deb de la 16 exécute nodejs à la construction : `cd web && node build.mjs` ([`debian/rules`](../debian12/packaging/debian/rules), ligne 18). Il faut donc un Node d'une ligne maintenue dans le chroot de noble, sans paquet d'Ubuntu.

## Ce qui est déjà lu (sans réseau)

- **Ce que fait `build.mjs`** ([`poc/sample-app/web/build.mjs`](../../../sample-app/web/build.mjs)) : il copie `marked.umd.js` depuis `node_modules`, puis écrit `dist/index.html` en remplaçant `__README__` par `JSON.stringify` du README. Il n'emploie que `node:fs`, `node:path` et `node:module` (`createRequire`), sans dépendance native ni réseau. **Prédiction, à mesurer** : `web/dist` est identique octet pour octet quelle que soit la ligne de Node, donc le binaire Go aussi.
- **La voie de Go amont, à calquer** (briques 07d et 16) :
  - l'archive est vérifiée sur l'hôte (sha256 publié par l'amont, puis signature `.asc` par `gpgv` sur une clé épinglée) et publiée dans Zot comme artefact OCI sous `entrees/builders/go` ([`entree-go.sh`](../../07d-deb-go126/entree-go.sh)) ;
  - la pipeline du constructeur fixe le digest de l'artefact et le sha256 de l'archive ([`builder-sbuild.signee.yaml`](../auto-amorcage/pipelines/builder-sbuild.signee.yaml), lignes 236 à 240 et 475) ;
  - `construire-builder` revérifie le sha256, puis ajoute `./usr/local/go` au tar du chroot, propriétaire 0, triée, `mtime` 0 ([`construire-builder.signee.yaml`](../auto-amorcage/taches/construire-builder.signee.yaml), lignes 93 à 98 et 137 à 140) ;
  - le paquet trouve Go par `PATH := /usr/local/go/bin:$(PATH)`, **hors `Build-Depends`** ([`debian/rules`](../debian12/packaging/debian/rules), ligne 5).
- **Ce qui change dans le paquet de noble** : `Build-Depends: debhelper-compat (= 13), nodejs` ([`debian/control`](../debian12/packaging/debian/control), ligne 5) perd `nodejs`, et `debian/rules` gagne le chemin de Node. Le dessin ne prévoyait qu'un `debian/changelog` propre ([`u24-dessin.md`](u24-dessin.md), ligne 50) : c'est un **écart au dessin**, à consigner.
- **Node.js au doc 04** : aucune entrée pour le projet amont (seulement nodejs 18 de Debian, ligne 153, et nodejs de noble, ligne 155).

## Ce qui n'est pas lu (inconnues)

1. Les lignes de Node maintenues au 10/12/2026 et leurs dates de fin (pas de mémoire : à relever).
2. La forme des signatures de nodejs.org (fichier de sommes signé, clés des publieurs, ancrage de ces clés par un second canal).
3. La santé du projet au sens du doc 04 (Scorecard de `nodejs/node`, avis de sécurité, contributeurs et employeurs).
4. La taille de l'archive et ce qu'elle contient (binaire lié dynamiquement ou non, `npm` inclus).
5. Si le binaire de Node d'amont tourne sur la glibc de noble (Go amont est statique, mesuré pour bookworm ; Node ne l'est probablement pas).

## Jalons proposés

| Jalon | Contenu | Accord |
|---|---|---|
| **N1** | Relevé réseau : liste des versions et lignes, fichier de sommes et sa signature pour la version candidate, clés des publieurs, Scorecard de `nodejs/node`. Hôtes à nommer dans les prédictions. Aucune archive téléchargée | nommé (hôtes) |
| **N2** | Verdict de Node.js amont au doc 04 (question), grille relue avant | réponse |
| **N3** | Téléchargement de l'archive de la ligne retenue, vérification sha256 et signature ; sur l'hôte, sans réseau : liaison (`readelf`), contenu, puis `build.mjs` sur la source de sample-app, `dist` comparé à celui de la cible trixie | nommé (téléchargement) |
| **N4** | Publication de l'archive dans Zot sous `entrees/builders/node`, sur le modèle d'`entree-go.sh` (définitif : rien ne s'efface dans Zot) | nommé (écriture Zot) |
| **N5** | Paquet de noble (control et rules) et variante de `construire-builder` qui ajoute Node au chroot ; ces changements entrent dans les jalons T et D du dessin, qui reprennent ensuite (I, L1, BE1, T, B, L2, P, D, Q, S, RV) | à l'intérieur de T et D |

Le prix des jalons du dessin (I à RV) ne change pas, sauf T et D (un workspace et quelques lignes de plus) ; L1 perd `nodejs` de la liste du chroot.

## Estimation et budget

- **Estimation** (pas une mesure) : N1 à N4 en **environ 4 h** de session, préparation, relectures et consignation comprises ; N5 noyé dans T et D. Appui : l'entrée de Go amont (`entree-go.sh`, 76 lignes) existe et se calque.
- **Budget proposé : dans la 16.** Ce chantier sert le seuil de la 16 (ubuntu-24.04) et rien d'autre. La règle des 2× de la 16 s'applique. Le chantier de [`q-amorce-trixie.md`](q-amorce-trixie.md) avait été mis à part parce qu'il touchait plusieurs briques (06, 07d, 08, 09) ; ce n'est pas le cas ici.

## Remarque, non proposée

`build.mjs` ne fait que copier deux fichiers et remplacer une chaîne. Une construction de `web/dist` sans Node serait donc concevable. Elle changerait sample-app pour toutes les cibles, et n'est ni évaluée ni proposée : elle est écrite pour que le choix reste visible.

## Suite

Une fois ce cadrage relu : les prédictions de N1, à sec, avec les hôtes nommés ; puis la question de lancement de N1.

## Relectures

- La relecture du conseiller se fait après le commit de ce cadrage.
