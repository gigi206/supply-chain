# Brique 16, Ubuntu 24.04 : sortie après « Risqué » pour `dumb-init`

Écrite le 25/12/2026 (2026-12-25T20:06:16Z, `date -u`), après le verdict du propriétaire (20:04:03Z, [grille](verdict-u24-dumb-init.md)). **Lecture locale seulement** : dépôt, journaux archivés, code de sbuild 0.85.7 et 0.89.3 dans le cache. La cible est **suspendue**.

## Ce qui bloque

L'image publiée par B a une racine noble, donc sbuild 0.85.7. En mode `unshare`, ce sbuild ajoute `dumb-init` aux dépendances sans condition (`Build.pm`, lignes 828 à 831). Aucune option lue ne le retire.

Le chroot noble n'est pas en cause : c'est l'outil **autour** de lui qui l'est.

## Options proposées

| Option | Contenu | Prix |
|---|---|---|
| **« Racine Debian 13 (Reco.) »** | Même montage que Debian 12 : la graine `sbuild-debian13@627a3614` bâtit une racine trixie (sbuild 0.89.3, mmdebstrap 1.5.7) et un chroot noble. Le deb est toujours compilé dans Ubuntu 24.04, avec ses paquets | T et B à refaire en partie (détail plus bas). Rouvre « Garder ubuntu:24.04 (A) », choisi le 10/12 |
| **« Retirer la cible »** | Ubuntu 24.04 sort de la matrice, avec ce motif | Rien à construire. Le seuil de la 16 (README racine, ligne 136) n'est pas tenu pour cette cible : écart à consigner. Restent acquis : le verdict de Node amont et BE1b. Restent en service sans usage : la politique 443, sa ConfigMap, 4 TaskRuns et un PVC de 2 Gio ; leur retrait se demande à part |
| **« Laisser suspendue »** | Pas de choix maintenant ; la suite est une cible rpm | Rouvre la décision des 2× (« nouvelle décision avant toute cible rpm », 18/12). Mêmes objets laissés dans le cluster |

## Pourquoi rouvrir la graine

Elle a été refusée le 10/12, quand rien n'était mesuré pour noble. Trois points étaient alors écrits « non mesurés » ([cadrage](u24-cadrage.md), ligne 86) :

| Point du 10/12 | Aujourd'hui |
|---|---|
| mmdebstrap 1.5.7 vers noble | **mesuré** par BE1b : même chroot au bit près que mmdebstrap 1.4.3, `835c2f4a…`. Réserve : 1.5.7 pris dans un substitut de la graine, sans `mknod` |
| sbuild de trixie dans un chroot noble | **non mesuré**. Lu : 0.89.3 ne cite pas `dumb-init`, et ses dépendances de base sont `build-essential`, plus `fakeroot` si dpkg-dev est antérieur à 1.22.12 (noble : 1.22.6) |
| clé d'Ubuntu en entrée | **voie lue, non essayée** : `ubuntu-keyring` est dans la liste du chroot, avec son sha256 fixé |

Les faits mesurés depuis sont BE1b, L2 (`dumb-init` est installé, et c'est le seul paquet de `universe` du verrou) et le relevé de santé. Le verdict, lui, est une décision : il interdit de construire le deb avec la racine noble en mode `unshare`.

## Ce qui resservirait, ce qui serait refait

| Élément | Sort |
|---|---|
| Listes du chroot, chroot `835c2f4a…`, Go et Node amont | inchangés |
| Politique réseau 443 et lot de certificats | inchangés, déjà en service |
| `prefetch-deb` de noble (`18d7f11a…`), `preparer-builder` (`a4ec4cde…`) | resservent tels quels (déduit de leurs paramètres, à vérifier). La première tourne dans l'image `ubuntu:24.04`, qui garde donc cet usage |
| `construire-builder` | **à refaire** : fusion des versions de Debian 12 et de noble ; pod d'essai, puis signature |
| Pipeline `builder-sbuild` | **à refaire** et à signer |
| Image `sbuild-ubuntu2404` | **à rebâtir** (B) |
| Verrou de L2 | à refaire en simulation locale ; 152 paquets attendus, soit 153 moins `dumb-init` (déduit) |
| Image `4f4bc2bc…`, bundles `3a3c57c4…` et `858edfad…` | restent dans Zot, sans usage |

**Témoins attendus** : la couche racine de Debian 12 (`999a0ae4…`) et la couche du chroot déjà publiée par B (`5fb368fa…`). Les deux à la fois demandent **deux dates de construction** : la pipeline de Debian 12 passe `1789199741`, celle de noble `1796860800`, et chaque tâche n'a aujourd'hui qu'un paramètre `sde`. La fusion devra donc en avoir deux ; sinon, un seul témoin tient. Prédiction, pas une mesure.

**Étiquette** : `16-u24` n'est jamais déplacée ; les nouveaux bundles prendront une étiquette neuve.

**Gains lus** :
- `dumb-init`, mmdebstrap 1.4.3 et sbuild 0.85.7 ne servent plus à noble ;
- la plateforme et la VM de rejeu ont le même sbuild amont et le même mmdebstrap amont. BE2 (comparer les deux sbuild) perd son objet ;
- mmdebstrap 1.5.7 avec `mknod` est mesuré dès le pod d'essai, et non plus à RV.

## Risques, et comment les mesurer avant toute signature

1. **sbuild 0.89.3 sur le chroot noble** : jamais lancé.
   - Appui : bookworm a lui aussi un dpkg-dev antérieur à 1.22.12, et l'étape `fakeroot` de sbuild 0.89.3 y a tourné (D-10, D-12).
   - Premier essai : un petit paquet **sans dépendance de construction hors `build-essential`**. Il manque alors `fakeroot` et `libfakeroot`, à télécharger depuis `snapshot.ubuntu.com` sous accord nommé. Cet essai ne dit rien du vrai paquetage, qui installe en plus les autres paquets relevés par L2 (35, moins `dumb-init`) : celui-là se mesure au banc de D.
2. **mmdebstrap 1.5.7 avec `mknod` sous `--skip=output/dev`** : jamais joué. « `./dev` vide » et `835c2f4a…` seront des critères du pod d'essai.

Si l'un échoue, on revient au choix entre retirer et suspendre, sans avoir rien signé.

## Temps

- **La 16 en est à 502,1 h** de calendrier (du 04/12 à 22:00:45Z au 25/12 à 20:09:23Z). La borne écrite le 18/12 était de 355 à 405 h : elle est **dépassée**.
- **Ubuntu** : 178,0 h depuis le 18/12 à 10:09:50Z, pour une borne de 31 à 80 h, dépassée depuis le 21/12. La règle écrite est « au-delà de 80 h sans fin de RV, nouvelle décision » : **cette question la porte**.
- Surcoût de refaire T et B, deux repères, attentes et incidents compris : **7,7 h** pour Debian 12, **262,8 h** pour Ubuntu (du 14/12 à 16:11:32Z au 25/12 à 15:00:26Z, dont la panne de libvirt, le manque de mémoire et les jours sans séance). Le vrai chiffre n'est pas connu.
- Le reste (L2 à la fin du rejeu) était à faire de toute façon : 72,1 h pour Debian 12.
- Nouvelle borne proposée : **80 h de calendrier à partir de la réponse**, puis nouvelle décision. La même borne a déjà été dépassée une fois.

## Ce que lance « Racine Debian 13 (Reco.) »

La préparation à sec et les simulations locales sans réseau. La première rejoue L2 avec les règles de sbuild 0.89.3 ; critères : 152 paquets, aucun de `universe`, `fakeroot` et non `pseudo` (l'écart du passage 1 de L2 pour Debian 12). **Rien d'autre** : ni téléchargement, ni VM, ni pod, ni signature, ni écriture dans Zot. Viendraient ensuite, chacun avec sa question : le téléchargement des deux paquets, le pod d'essai, les signatures et la publication, puis B.

## Sorties non proposées

| Sortie | Motif |
|---|---|
| sbuild 0.85.10 (`-updates`) | demanderait aussi `dumb-init` (déduit du changelog) |
| sbuild 0.88.3 (`-backports`) | présence de `dumb-init` non établie ; poche écartée le 10/12 |
| Mode `schroot` de sbuild 0.85.7 | la dépendance n'est pas ajoutée dans ce mode (lu), mais il demande `schroot`, un outil neuf sans verdict, et un autre montage du pod ; non évalué |
| Modifier sbuild, ou fournir un faux `dumb-init` | outil de construction modifié à entretenir ; contourne le verdict |

## Recommandation

**« Racine Debian 13 »**. C'est la seule option qui mène la cible au seuil de la 16 sans `dumb-init`, par un montage déjà éprouvé de bout en bout pour Debian 12. Son risque principal se mesure avant toute signature. Le temps plaide contre elle : la 16 a dépassé sa borne, et « Retirer la cible » est le choix cohérent si le calendrier prime.

## Statut

Répondue : « 1 », verbatim, soit « Racine Debian 13 (Reco.) », à 2026-12-25T20:12:55Z (question à 20:09:55Z). La borne de 80 h court jusqu'au **2026-12-29T04:12:55Z**. La réponse rouvre et remplace « Garder ubuntu:24.04 (A) » du 10/12 pour la racine ; l'image `ubuntu:24.04` reste celle de `prefetch-deb`.

## Relectures

Relue par le conseiller sur `c2dbc9b1`, avant la question. Retouches faites ensuite, **non relues** : temps de la 16 et second repère, deux dates de construction, étiquette neuve, portée du premier essai, second risque, objets laissés en service, critères de la simulation.
