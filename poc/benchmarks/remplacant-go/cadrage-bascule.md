# closure : préparer à sec la bascule de Hermeto vers closure

Accord : « Oui, la préparer à sec ». Portée : ni signature avec une vraie clé, ni cluster, ni changement sur la branche principale.
**La bascule elle-même n'est pas décidée.** Écrit le 2026-12-28T21:00:02Z, avant toute mesure. Branche principale lue au commit `d0f38949`.

## Ce que « basculer » veut dire ici

La fermeture applicative de `sample-app` (modules Go et paquet npm) serait produite par closure et non plus par Hermeto, pour le deb,
le rpm et les deb de la brique 16. Son digest passe de `50dc73f7` à `7959d4bb` : les artefacts gardent le leur, leurs pipelines non.

**Basculer n'est pas retirer Hermeto.** (*lu*)
- `preparer-deb` et `preparer-rpm` tournent dans l'image `outils-prefetch@68e0ae70`, qui contient Hermeto ; elles n'y prennent que Go et
  Python. Le rejeu indépendant exige cette image parmi les entrées.
- La voie image garde sa propre fermeture (`74c265e7`) et sa tâche Hermeto (`5e7e5662`).

## Trois sortes de valeurs

| Sorte | Valeurs | Dans les correctifs |
|---|---|---|
| Connues maintenant | fermeture `7959d4bb`, tâches `6a97118d` et `0765bf98`, image `6f9359b1`, sha256 des deux fichiers de tâche signés | écrites |
| Connues après la vraie signature | sha256 du fichier et digest du bundle des pipelines | `A_REMPLIR` |
| Connues après les runs | provenances, relevé `dates-git.tsv` (produit par `releve-dates.py`, jamais à la main) | hors des correctifs |

Un digest obtenu avec une clé jetable n'est jamais écrit dans un correctif.

## Ce que je prépare

1. `bascule/` : cinq pipelines **non signées** (fermeture closure vers `builds/fermetures/sample-app-sources` ; deb, rpm, deb de Debian 12
   et d'Ubuntu 24.04, où seule la valeur `fermeture-sources` change).
2. `bascule/principale.patch` : `rejeu.sh`, `rejeu-bloc.sh`, `construction-go-4.sh`, `m1b-construction.sh`, `m5b-republier.sh`,
   `m5b-rejeu.sh`. Le rejeu de zéro republie closure depuis ses fichiers signés, sans clé, comme `republier` le fait déjà pour le deb.
   Les pipelines signées d'aujourd'hui restent en place ; les nouvelles vont dans des fichiers et sous une étiquette neufs (`bascule`).
3. `banc/bascule.sh` : rendu et répétition, avec clés, Zot et copie de la principale jetables.

## Prédictions

| N° | Prédiction | Réfutée si |
|---|---|---|
| **BA-1** | Les deux tâches closure réellement signées, poussées par la fonction `bundle` de la principale dans un Zot jetable (`TZ=Europe/Paris`, sans `SOURCE_DATE_EPOCH`), redonnent `6a97118d` et `0765bf98` ; en `TZ=UTC`, deux autres digests | un écart, ou UTC égal |
| **BA-2** | L'image closure se recopie de l'hôte au digest `6f9359b1` | un autre digest |
| **BA-3** | Le script de `publier-fermeture` v3 lui-même, dépôt `sample-app-sources`, donne `7959d4bb` : le nom du dépôt n'entre pas dans le digest | un autre digest |
| **BA-4** | Pipelines rendues : par rapport à la version en service, seules changent la signature et `fermeture-sources` (pour la fermeture : les deux tâches). Signature jetable acceptée par sa clé, refusée par une autre et par celle de la plateforme ; copie altérée refusée ; deux poussées, même digest ; PipelineRun admis par digest, refusé par étiquette | un écart |
| **BA-5** | Le correctif s'applique sur la tête de la principale ; `bash -n` passe ; tant qu'il reste un `A_REMPLIR`, le contrôle des fichiers signés s'arrête, avec ce motif | s'applique mal, ou passe sans être rempli |
| **BA-6** | Copie corrigée et remplie de valeurs jetables : contrôle statique de l'ordre des références à 0 ; en retirant l'image closure des produits, il en trouve ; les étapes neuves poussent les trois fichiers aux digests attendus ; `pipeline_ref` de `m5b-republier.sh` relit la nouvelle valeur | un écart |
| **BA-7** | Porte, listes de la tête (`2a44a9dd`, 30 références) et du cluster (`1dbe9f5b`) : deb admis avec Hermeto, avec closure et avec les deux provenances. Liste d'avant (`f09d666e`) : closure refusé par `fermeture_plateforme` | un écart |
| **BA-8** | Les scripts des deb de la brique 16 (`d12-d2.sh`, `u24-d2.sh`) sont conformes avant le correctif et **s'arrêtent après** sur `fermeture-sources` : ils lisent `SOURCES_ATTENDUES` dans `rejeu-bloc.sh` et le comparent à leurs pipelines | ils passent après, ou échouent avant |
| **BA-9** | L'étape `comparaison` de `s4b.sh` ne vaut plus : elle attend « 8 6 1 » fichiers, closure en donne « 7 3 1 ». Elle n'est pas dans le rejeu de zéro | un autre compte, ou l'étape est dans le rejeu |
| **BA-10** | Déclencheur du deb rendu avec l'ancienne puis la nouvelle pipeline : une seule ligne change ; le retour redonne le fichier d'origine à l'octet près | plus d'une ligne |

## Limites, dites d'avance

- Les provenances de closure sous `sample-app-sources` n'existent pas : BA-7 emploie la vraie provenance du 28/12, dépôt renommé. Énoncé
  synthétique, signature non jugée.
- Le script qui jouerait la bascule dans le cluster n'est pas écrit : il aurait sa propre préparation, après la décision.
- La porte ne juge pas la fermeture du rpm (trou déjà inscrit dans la brique 05).

## Résultats, écrits à 2026-12-28T21:14:13Z

Journal : [`resultats/bascule-repetition.txt`](resultats/bascule-repetition.txt), 82 contrôles au premier passage complet, 0 écart, principale `d8b779c8`
(la tête a avancé de deux commits pendant le travail, `d0f38949` au premier passage ; aucun des six scripts corrigés n'y change).

| N° | Verdict |
|---|---|
| BA-1 à BA-4 | **tenues** au premier passage |
| BA-5 | **tenue au second passage** : arrêt sur `A_REMPLIR_SOURCES_SHA`. Au premier, `entree` s'arrêtait avant, sur la graine absente (ci-dessous) |
| BA-6 | **tenue au troisième passage** : 11 fichiers signés, 0 référence citée avant d'être produite, trois poussées aux digests attendus |
| BA-7 | **tenue**, provenance de closure synthétique (dépôt renommé), signature non jugée |
| BA-8 | **tenue** : `D2-3` et `UE-3` s'arrêtent sur `fermeture-sources` une fois le correctif posé |
| BA-9, BA-10 | **tenues** |

Trois corrections faites **après** une mesure, toutes dans le banc ou le correctif, aucune dans une prédiction :
1. `graine_disposition` est remplacée par un bouchon dans la copie jetable, la graine n'étant plus sur l'hôte. **Ce contrôle de `entree`
   n'est donc pas exécuté ici.**
2. L'en-tête de `rejeu.sh` décrivait encore l'étape `taches_sources` : phrase corrigée dans le correctif.
3. Le banc réutilisait un `TAG` ; le vrai script en exige un neuf par tentative.

Le banc et les rendus sont commités avec les résultats, et non avant : seules les prédictions l'étaient (`d3046054`).

## Constat hors bascule : le rejeu de zéro ne peut plus être joué

**Levé le 2026-12-28 à 22:13:58Z : toutes les entrées relevées sont remises**, rejeu non rejoué : [cadrage-remise-en-place.md](cadrage-remise-en-place.md) ; le tableau ci-dessous est partiel.

Réécrit à 2026-12-28T21:29:45Z : la première version ne citait que deux pertes et cherchait la cause au mauvais endroit.

*Mesuré* : des fichiers dont le rejeu a besoin ont disparu de `~/.cache/supply-chain-poc` sur l'hôte.

| Perdu | Lu par | Avant ou après le démontage | Copie connue |
|---|---|---|---|
| graine `sbuild-debian13@627a3614` (`08/telechargements/oci/graines`) | `rejeu-bloc.sh entree` | avant | aucune trouvée sur l'hôte ; Zot, `plateforme/graines/sbuild-debian13` (copiée le 05/12, non relue) |
| `banc-digest-o`, `banc-digest-b` (`05/rejeu-entrees/m1bt-20-05`) | `m5b-rejeu.sh entree` | avant | leurs valeurs sont dans `m1b-pipeline.sh` |
| manifeste `41c639b7` du layout de M4a (`05/rejeu-entrees/m4a-05`) | `m5b-rejeu.sh entree` | avant | `08/travail/m5b-8-artefact-05/layout-temoin`, que le démontage efface |
| image Debian des VM (`08/telechargements/debian`) | `vm.sh creer`, l. 79 | **après** | non cherchée |
| le reste de `08/telechargements` (caches d'images, `conforma-policy`…) | divers | non relevé | non cherchée |

Conséquences, *lues* dans les scripts et non jouées, avec ou sans closure :
- sous `DISTRO=rke2`, un rejeu s'arrête avant le démontage : rien n'est détruit. **Corrigé le 2026-12-28 : sans cette variable (`k3s` par
  défaut), aucune garde ne tourne et les VM seraient détruites** (cadrage-remise-en-place.md, « Garde absente par défaut ») ;
- **remettre seulement les entrées contrôlées avant serait dangereux** : `vm.sh detruire` passerait, puis `vm.sh creer` s'arrêterait sur
  l'image Debian absente ;
- la copie de la graine dans Zot est peut-être la dernière, et un démontage l'effacerait.

**Date** (*mesuré*) : plus de 16 000 dossiers de `~/.cache/supply-chain-poc` (03, 05, 07a, 07c, `w`…) portent une date de modification du
11/12/2026 entre 00:15 et 00:45, heure locale ; celui des `banc-digest` porte 00:25:59. Pour `08/telechargements`, recréé le 18/12 par une
reprise d'OpenBao, la date est perdue : présent le 07/12, absent le 11/12 à 18:14Z. Même cause *supposée*, non prouvée.

**Cause non établie** : aucune commande des sessions relues ne vise ces dossiers. Le correctif range l'image de closure dans ce même
dossier `oci/` : `entree` la contrôle avant le démontage, mais l'emplacement est à revoir tant que la cause n'est pas connue.

## Ce que la bascule demanderait, si elle est décidée

1. Attendre la fin d'Ubuntu 24.04 (brique 16) : BA-8 montre que ses scripts s'arrêteraient.
2. Cinq signatures avec la clé des tâches (lue, jamais affichée) : fermeture, deb, rpm, deb de Debian 12, deb d'Ubuntu 24.04.
3. Allumer les trois VM, desceller OpenBao ; pousser les pipelines dans Zot avec le compte `poc-ecriture` ; jouer la fermeture, puis les
   constructions ; changer le déclencheur du deb.
4. Remplir puis appliquer `principale.patch` sur la branche principale, régénérer `dates-git.tsv`.
5. Choix du propriétaire : copier sur la principale les seuls fichiers signés, ou fusionner la branche de closure ; rejouer ou non le
   rejeu indépendant, qui épingle une exécution faite avec Hermeto.

Non joués avec closure : VSA, scan, rejeu indépendant, deb de Debian 12 et d'Ubuntu 24.04, constructions dans le cluster avec les bundles du
28/12, rejeu de zéro, autre projet que `sample-app`. Après la bascule, retirer closure de la liste revue ferait refuser les artefacts.

## Suite après relecture : deux prédictions, écrites à 2026-12-28T21:26:14Z, avant mesure

Le conseiller relève que la répétition ne joue que cinq étapes de `rejeu-bloc.sh`. Les autres copient ou réécrivent du texte pris dans des
scripts que le correctif change (`construction-go-4.sh`), et tournent après le démontage.

| N° | Prédiction | Réfutée si |
|---|---|---|
| **BA-11** | Les 13 fonctions de chargement et variantes de `rejeu-bloc.sh` passent sur la copie corrigée et remplie comme sur la copie d'origine ; dans les fichiers rendus, seules changent deux lignes, celles qui portent la pipeline du deb (`PIPEGO` et `PIPE_DEB`) | un arrêt, une autre ligne |
| **BA-12** | `m5b-rejeu.sh entree`, joué pour de vrai dans les deux copies, contrôle 5 fichiers signés sans écart | un arrêt |

### Verdicts, écrits à 2026-12-28T21:29:45Z

Journal complet rejoué, principale `d89e91ab` : 90 contrôles, 0 écart. Il remplace celui des 82 contrôles.

- **BA-11 : tenue au troisième passage**, après deux corrections du banc : journal de `lien_cle` fourni (celui du 01/12, que le rejeu produit
  lui-même), et attendu de 8 contrôles de syntaxe au lieu de 7. Les deux lignes qui changent étaient justes dès le premier passage.
- **BA-12 : tenue au troisième passage, avec deux contrôles neutralisés** dans les deux copies, avant comme après le correctif : les `banc-digest`
  sont refaits depuis les valeurs attendues (contrôle circulaire) et le manifeste de M4a est un bouchon. Les 5 fichiers signés, dont la
  pipeline du rpm corrigée, sont réellement contrôlés.

Ne sont **pas** joués : les étapes qui touchent le cluster, Zot ou une VM, donc aucune construction.

### Restes, relevés par recherche sur la principale

Aucun de ces fichiers n'est dans le correctif. Dans le rejeu : aucun effet relevé (`s4d.sh` n'y joue que `reseau`, `rejeu.sh` ne cite `8ca3739a`
qu'en commentaire). Hors du rejeu :
- **à reprendre à la bascule** : `declencheurs-go-4.sh` (référence du déclencheur), `dates-git.tsv` (à régénérer), les pipelines de Debian 12 et
  d'Ubuntu 24.04 (rendues ici, à signer) ;
- **s'arrêteraient après le correctif** : `d12-d.sh`, `d12-d2.sh`, `u24-d.sh`, `u24-d2.sh`, qui lisent `SOURCES_ATTENDUES` (les deux `-d2` mesurés,
  les deux autres *lus*) ;
- **mesures passées et bancs, à laisser** : `m1b-r1r8.sh`, `m4a.sh`, `m4c.sh`, `m5.sh`, `s6b.sh`, `construction-go.sh`, `temoin-deb.sh`,
  `porte_test.rego`, `revision-epinglage-2.patch`, les bancs sous `resultats/`, `c45-banc.sh`.

## Avant de poser la question au propriétaire (29/12/2026)

Demande : « Oui » à « voulez-vous que je prépare maintenant la présentation du choix ». La brique 16 est close (`56b6d199`), le motif d'attente est levé.

**Répétition rejouée** sur la principale `56b6d199`, 2026-12-29T10:08:31Z à 10:08:52Z ([journal](resultats/bascule-repetition-2912.txt)) : 77 contrôles, 0 écart. L'étape
`porte` n'est pas rejouée : `politique/` n'a pas changé depuis `d89e91ab`. `principale.patch` s'applique, avec 6 lignes de décalage dans
`rejeu.sh` (la garde du 29/12).

**Ce que la bascule apporterait à `sample-app`, mesuré sur `7959d4bb` ou lu dans la principale :**

| Point | Hermeto, en service | closure |
|---|---|---|
| Dépendances tierces | 2 (`chi`, `marked`), mêmes octets | 2, mêmes octets |
| SBOM de la fermeture | écrit, puis **non publié** (`publier-fermeture`, « SBOM de Hermeto non publié ») | publié dans la fermeture, en CycloneDX et en SPDX, avec un relevé par fichier (`closure.json`) |
| Arêtes | aucune (mesuré sur d'autres projets, pas sur celui-ci) | 4 |
| Licences | aucune (idem) | 1, celle de `marked` (MIT) ; aucune pour Go, par construction |
| Lecteur de ce SBOM aujourd'hui | aucun | **aucun en service** : le scan fait le sien par `syft` sur le dépôt git au commit construit et sur l'artefact (`scanner.sh`, `source_commit` et `artefact`) |

Les artefacts publiés ne changent pas d'un octet (deb et rpm mesurés dans le cluster le 25/12, image sur l'hôte). Le gain est donc un relevé plus riche, rangé avec la fermeture ;
l'exploiter serait un travail à part.

**Depuis la première rédaction** : `d12-d2.sh` et `u24-d2.sh` ne bloquent plus une construction en cours. `rejeu-u24.sh` et ses scripts citent le dépôt `sample-app-sources`, pas l'ancien digest :
rien à y changer, mais le rejeu d'Ubuntu serait à refaire sur un artefact construit avec closure. closure n'est toujours branché nulle part.

**Corrigé après relecture du conseiller** : la première version disait que le scan lit la fermeture. C'est faux : il lit le dépôt git et l'artefact. Les SBOM que closure ajoute à la fermeture ne
peuvent donc pas changer un scan (*lu*). Autres lecteurs, tous des bancs hors service et hors du rejeu : `07a-sbom-grype/bench.sh` (SBOM de Hermeto rattaché à une fermeture de banc) et
`13a-licences/licences.py --closure`, appelé par `13a-licences/bench.sh`.

**Pipeline d'Ubuntu** : le fichier dont part `bascule/sample-app-ubuntu2404.yaml` (`192da865…`, signé à 20:16:01Z) est celui du bundle `e6d7be52…`, qui a construit `9a39e898…`
(`u24-d2-signer-pipeline.log`, `u24-d2-bundle-pipeline.log`, `u24-d2-build.log`).

## Décision du propriétaire : « Pas maintenant » (relevée à 2026-12-29T15:49:46Z)

Question : « Que choisissez-vous pour `sample-app` : « Pas maintenant », « Garder Hermeto » ou « Basculer vers closure » ? » Réponse, verbatim : « Pas maintenant ».

**Effet** : Hermeto 0.64.0 reste en service, closure reste hors service et dans la liste revue. La question reste ouverte. Rien n'est signé, allumé, écrit dans Zot ni changé sur la principale.

La session a d'abord présenté le choix sans recommandation. Le propriétaire a ensuite demandé l'avis du conseiller, qui était « Pas maintenant » : aucun gain en service pour `sample-app`, un coût
immédiat, une chaîne non éprouvée de bout en bout avec closure.

**Ce qui ferait reposer la question** (critères du conseiller, transmis avec la question) :
- un lecteur du SBOM de fermeture mis en service, pour les licences ou le scan ;
- un projet réel hors de Go et npm, ou pour lequel les arêtes et les licences comptent ;
- la volonté du propriétaire d'éprouver closure en conditions réelles.

La brique 21 (`poc/bricks/21-applications/README.md` sur la principale, lue à `7cf404c8`) propose caddy, en Go, pour commencer : elle ne déclenche aucun de ces cas à elle seule. Elle fait dépendre
les autres langages du choix entre Hermeto et closure : la question reviendra au plus tard là. L'ADR 0009 ne fixe pas d'échéance de mise en service.

**Avant de reprendre** : rejouer `banc/bascule.sh` sur la tête du moment. La dernière répétition vaut pour `56b6d199`.
