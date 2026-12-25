# Brique 16, Ubuntu 24.04 : premier essai de sbuild 0.89.3 sur le chroot noble, prédictions

Écrit le 25/12/2026 (2026-12-25T20:16:28Z), à sec, après « Racine Debian 13 (Reco.) » ([question](u24-sortie2-question.md), risque n° 1). But : savoir **avant toute signature** si sbuild 0.89.3 travaille sur le chroot noble.

## Écart avec la question

La question annonçait le téléchargement de `fakeroot` et `libfakeroot`, sous accord nommé. **Il n'est pas nécessaire ici** : une doublure locale de `fakeroot` satisfait l'étape de sbuild. L'essai reste donc sur l'hôte, sans réseau, sudo ni cluster, et l'accord du 18/11 le couvre.

## Montage

| Élément | Valeur |
|---|---|
| Racine | copie neuve de `06/lintian/chroot`, qui porte `sbuild 0.89.3+deb13u4`. C'est un **substitut** de la racine Debian 13 |
| Chroot | tar de BE1b, `835c2f4a…`, sans Go ni Node |
| Commande | options de `construire-deb` (Debian 12), `noble` au lieu de `bookworm` |
| Paquet | natif, un programme C, sans `debhelper` ni dépendance de construction, `Rules-Requires-Root: no` |
| Doublure | `fakeroot 0~essai`, dont le programme échoue s'il est appelé |
| Identités | `constructeur:1:65536` au lieu de `100000:65536` : l'espace de l'hôte n'a que 65 537 uid |

Le même script vérifie la voie de la clé d'Ubuntu écrite dans la [tâche fusionnée](../ubuntu2404/racine-debian13/taches/construire-builder.yaml).

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| SB-1 | Chroot `835c2f4a…` ; sbuild et `libsbuild-perl` en `0.89.3+deb13u4` | haute |
| SB-2 | `ubuntu-keyring` du cache égal au sha256 de la liste ; son trousseau égal à celui de BE1b (2 fichiers) | haute (lu pendant l'écriture) |
| SB-3 | Une seule interface, `lo` | haute |
| SB-4 | sbuild : code 0, `Status: successful` | moyenne : jamais joué, et l'espace imbriqué est propre à l'hôte |
| SB-5 | `dumb-init` absent du journal et du chroot | haute |
| SB-6 | Étape « Install fakeroot » jouée ; trois paquets installés (la doublure et les deux factices de sbuild) ; doublure jamais appelée | moyenne |
| SB-7 | Aucune ligne apt en http(s) ; pendant la compilation, `lo` seule | haute |
| SB-8 | Compilation dans Ubuntu 24.04, gcc 13.3.0 | haute |
| SB-9 | Un `.deb` et un `.buildinfo`, `Build-Origin: Ubuntu`, dpkg 1.22.6ubuntu6.6 | moyenne |
| SB-10 | Sans la doublure, échec à l'installation des dépendances (`install-deps`) | moyenne |

## Issues écrites d'avance

| Issue | Lecture |
|---|---|
| SB-4 en échec, cause propre à l'hôte (espaces de noms, montages) | rien n'est conclu sur noble ; l'essai se refait en pod, sous accord |
| SB-4 en échec, cause propre à noble (apt, dpkg, base) | la recommandation tombe ; retour au choix entre retirer et suspendre |
| SB-4 tenue | le risque n° 1 est levé **pour ce petit paquet et ce substitut** |

## Ce que l'essai ne dira pas

Rien sur le vrai `fakeroot` de noble, le vrai paquetage, `debhelper`, Go et Node dans le chroot, ni la racine réelle dans un pod Kata.

## Relectures

Texte et script relus par le conseiller sur `37a7eac2`, avant le lancement. Défaut trouvé par cette relecture, puis vérifié : sous `chroot`, le noyau refuse à sbuild de créer son espace d'utilisateurs (« Operation not permitted »). Correctif, **non relu** : `pivot_root`, et un contrôle « espace imbriqué possible » avant l'essai. Écart de forme : prédictions et script sont dans le même commit.

## Passage 1 (25/12/2026) : lecture défectueuse, rejoué

De 20:21:44Z à 20:22:20Z, sur `be2738a2` ([journal](u24-sb089-passage1.log)) : 14 OK, 3 KO, 4 écarts. sbuild a rendu le code 0 et produit un `.deb` et un `.buildinfo` ; la contre-épreuve a échoué, comme prévu. **Les KO et les écarts viennent du script** : hors terminal, sbuild n'écrit que quelques lignes sur sa sortie, et le journal complet est un fichier `.build` du dossier de sortie, que je ne lisais pas. Seule la lecture est corrigée (non relue) ; ni les prédictions ni le montage ne changent. Rejeu sans question, au titre de l'accord du 18/11 (local, sans réseau).

## Passage 2 (25/12/2026) : sbuild 0.89.3 construit sur le chroot noble

Fin à 20:23:19Z, sur `930febbc` ([journal](u24-sb089.log)) : 21 OK, 1 KO, 1 écart.

| N° | Issue | Mesure |
|---|---|---|
| SB-1 à SB-3 | **tenues** | chroot, sbuild et trousseau attendus ; `lo` seule ; espace imbriqué possible |
| SB-4 | **tenue** | code 0, `Status: successful`, en 16 s |
| SB-5 | **tenue** | `dumb-init` absent du journal et du chroot ; le PID 1 est `sbuild-usernsexec` |
| SB-6 | **KO de motif** | l'étape est bien jouée ; mon motif compte 2 lignes au lieu d'une. Les trois paquets prévus sont installés et la doublure n'est jamais appelée |
| SB-7, SB-8 | **tenues** | aucune ligne apt en http(s) ; `lo` seule pendant la compilation ; Ubuntu 24.04, gcc 13.3.0 |
| SB-9 | **tenue** | un `.deb`, un `.buildinfo`, `Build-Origin: Ubuntu`, dpkg 1.22.6ubuntu6.6 |
| SB-10 | **écart** | l'échec a lieu, et pour la cause prévue (« `fakeroot` […] not installable »), mais l'étape s'appelle `explain-bd-uninstallable`, non `install-deps` |

Le code de sortie du script est 1, à cause du KO de motif. Je ne rejoue pas pour l'effacer. La seconde ligne vient du titre « Install fakeroot build dependencies (apt-based resolver) » (**déduit du code** : `AptResolver.pm`, lignes 75 et 76, titre « Install $name build dependencies… » ; ni la ligne ni la valeur de `$name` n'ont été lues, le journal complet étant effacé).

**Lecture** : le risque n° 1 est levé **pour ce petit paquet et ce substitut**. Restent non mesurés : le vrai `fakeroot` de noble, le vrai paquetage avec `debhelper`, Go et Node, et la racine réelle dans un pod Kata.
