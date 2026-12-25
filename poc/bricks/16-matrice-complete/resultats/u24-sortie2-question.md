# Brique 16, Ubuntu 24.04 : sortie après « Risqué » pour `dumb-init`

Écrite le 25/12/2026 (2026-12-25T20:06:16Z, `date -u`), après le verdict du propriétaire (20:04:03Z, [grille](verdict-u24-dumb-init.md)). **Lecture locale seulement** : dépôt, journaux archivés, code de sbuild 0.85.7 et 0.89.3 dans le cache. La cible est **suspendue**.

## Ce qui bloque

L'image publiée par B a une racine noble, donc sbuild 0.85.7. En mode `unshare`, ce sbuild ajoute `dumb-init` aux dépendances sans condition (`Build.pm`, lignes 828 à 831). Aucune option lue ne le retire.

Le chroot noble n'est pas en cause : c'est l'outil **autour** de lui qui l'est.

## Options proposées

| Option | Contenu | Prix |
|---|---|---|
| **« Racine Debian 13 (Reco.) »** | Même montage que Debian 12 : la graine `sbuild-debian13@627a3614` bâtit une racine trixie (sbuild 0.89.3, mmdebstrap 1.5.7) et un chroot noble. Le deb est toujours compilé dans Ubuntu 24.04, avec ses paquets | T et B à refaire en partie (détail plus bas). Rouvre « Garder ubuntu:24.04 (A) », choisi le 10/12 |
| **« Retirer la cible »** | Ubuntu 24.04 sort de la matrice, avec ce motif | Rien à construire. Le seuil de la 16 (README racine, ligne 136) n'est pas tenu pour cette cible : écart à consigner. Le travail fait depuis le 10/12 ne sert plus |
| **« Laisser suspendue »** | Pas de choix maintenant ; la suite est une cible rpm | Rouvre la décision des 2× (« nouvelle décision avant toute cible rpm », 18/12) |

## Pourquoi rouvrir la graine

Elle a été refusée le 10/12, quand rien n'était mesuré pour noble. Trois points étaient alors écrits « non mesurés » ([cadrage](u24-cadrage.md), ligne 86) :

| Point du 10/12 | Aujourd'hui |
|---|---|
| mmdebstrap 1.5.7 vers noble | **mesuré** par BE1b : même chroot au bit près que mmdebstrap 1.4.3, `835c2f4a…`. Réserve : 1.5.7 pris dans un substitut de la graine, sans `mknod` |
| sbuild de trixie dans un chroot noble | **non mesuré**. Lu : 0.89.3 ne cite pas `dumb-init`, et ses dépendances de base sont `build-essential`, plus `fakeroot` si dpkg-dev est antérieur à 1.22.12 (noble : 1.22.6) |
| clé d'Ubuntu en entrée | **voie lue, non essayée** : `ubuntu-keyring` est dans la liste du chroot, avec son sha256 fixé |

Le fait nouveau est le verdict : la racine noble ne peut plus construire le deb en mode `unshare`.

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

**Deux témoins gratuits** sont attendus : la couche racine devrait être celle de Debian 12 (`999a0ae4…`) et la couche du chroot celle déjà publiée par B (`5fb368fa…`). C'est une prédiction, pas une mesure.

**Gains lus** :
- `dumb-init`, mmdebstrap 1.4.3 et sbuild 0.85.7 ne servent plus à noble ;
- la plateforme et la VM de rejeu ont le même sbuild amont et le même mmdebstrap amont. BE2 (comparer les deux sbuild) perd son objet ;
- mmdebstrap 1.5.7 avec `mknod` est mesuré dès le pod d'essai, et non plus à RV.

## Risque principal

Personne n'a encore lancé sbuild 0.89.3 sur le chroot noble. Pour ne pas le découvrir au banc de D, après signature, le premier essai le jouera **avant toute signature** : un petit paquet sur le chroot noble. Il manque deux paquets dans les caches (`fakeroot`, `libfakeroot`), à télécharger depuis `snapshot.ubuntu.com` sous accord nommé. S'il échoue, on revient au choix entre retirer et suspendre, sans avoir rien signé.

## Temps

- La borne d'Ubuntu (31 à 80 h depuis le 18/12 à 10:09:50Z) est dépassée depuis le 21/12 à 18:09:50Z. La règle écrite est « au-delà de 80 h sans fin de RV, nouvelle décision » : **cette question la porte**.
- Repère de Debian 12, attentes comprises : 7,7 h de T à la fin de B, puis 72,1 h de L2 à la fin du rejeu. Pour Ubuntu, seuls les 7,7 h sont un surcoût de cette option ; le reste était à faire de toute façon. C'est une **extrapolation**.
- Nouvelle borne proposée : **80 h de calendrier à partir de la réponse**, puis nouvelle décision.

## Ce que lance « Racine Debian 13 (Reco.) »

La préparation à sec et les simulations locales sans réseau. **Rien d'autre** : ni téléchargement, ni VM, ni pod, ni signature, ni écriture dans Zot. Viendraient ensuite, chacun avec sa question : le téléchargement des deux paquets, le pod d'essai, les signatures et la publication, puis B.

## Sorties non proposées

| Sortie | Motif |
|---|---|
| sbuild 0.85.10 (`-updates`) | demanderait aussi `dumb-init` (déduit du changelog) |
| sbuild 0.88.3 (`-backports`) | présence de `dumb-init` non établie ; poche écartée le 10/12 |
| Mode `schroot` de sbuild 0.85.7 | la dépendance n'est pas ajoutée dans ce mode (lu), mais il demande `schroot`, un outil neuf sans verdict, et un autre montage du pod ; non évalué |
| Modifier sbuild, ou fournir un faux `dumb-init` | outil de construction modifié à entretenir ; contourne le verdict |

## Recommandation

**« Racine Debian 13 »**. C'est la seule option qui mène la cible au seuil de la 16 sans `dumb-init`, par un montage déjà éprouvé de bout en bout pour Debian 12. Son risque principal se mesure tôt.

## Relectures

À relire par le conseiller avant la question.
