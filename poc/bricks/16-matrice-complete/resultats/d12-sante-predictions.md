# Brique 16, Debian 12 : santé de bookworm et de nodejs 18 (plan et prédictions, à sec)

Écrit le 2026-12-07 (11:00:41Z, `date -u` avant l'écriture), sur « continue » : préparation à sec, sans requête externe ni commande `kubectl`. Rien n'est lancé ; le relevé demande un accord nommé (hôtes et requêtes listés ci-dessous). Retouché après la relecture du conseiller (après `8543c219`).

## Pourquoi, et avant quoi

- Le [dessin](d12-dessin.md), ligne 136 : aucun verdict au doc 04 pour bookworm (`oldstable`) ni pour nodejs 18. Le jalon T signe et écrit dans Zot avant tout build : la question vient **avant T**.
- nodejs est sur le chemin : `Build-Depends: debhelper-compat (= 13), nodejs` ([`poc/packaging/debian/control`](../../../packaging/debian/control), ligne 5 ; même ligne dans la copie de la 07d).

## Grille : le précédent de dnf 4

Doc 04, ligne 140 (dnf 4, brique 05) :
- dnf 4 **remplit au sens littéral le critère « Risqué »** en amont (aucune release depuis plus de 12 mois) ;
- il est admis « À surveiller, chemin critique, par décision du propriétaire » parce que la distribution le reconstruit et le corrige encore (mises à jour **mesurées** : 3 en 12 mois) ;
- il **retourne à « Risqué »** si la distribution cesse de le reconstruire.

Deux bras donc :
- **nodejs 18** se juge sur les deux : l'amont (date de la dernière 18.x) et la distribution (Debian corrige-t-elle encore nodejs dans bookworm ?) ;
- **bookworm** se juge sur le second seul : Debian corrige-t-elle encore bookworm, et jusqu'à quand. « Par qui » (équipe de sécurité ou équipe LTS) reste **non mesuré** par ce relevé.

Autre issue prévue : « Sans entrée » (§1 du doc 04, ligne 24 : l'outil de distro sous le processus de sécurité de la distro ; précédent d'osbuild, admis sans entrée le 05/12).

## Lectures locales faites (sans réseau)

| Lecture | Valeur | Source |
|---|---|---|
| bookworm `main` | `Suite: oldstable`, `Version: 12.15`, `Date: Sat, 11 Jul 2026 10:16:37 UTC` | `InRelease` de l'instantané `20261105T000000Z`, signatures vérifiées ([`d12-releve-reseau.log`](d12-releve-reseau.log), lignes 6 à 15) |
| nodejs dans `main` | `18.20.4+dfsg-1~deb12u2` | `Packages` du même instantané |
| `debian-security-support` dans `main` | `1:12+2026.06.30`, sha256 `d3be827b…` (lu dans l'index) | idem |
| `distro-info-data` dans `main` | `0.58+deb12u7`, sha256 `f015ac69…` (lu dans l'index) | idem |
| dates de support (`debian.csv`) | **absentes** de la racine et du chroot trixie de la graine `627a3614` | `tar -t` des couches `999a0ae4` et `afb00709` |
| clés de sécurité | `debian-archive-{bullseye,bookworm,trixie}-security-automatic.asc` dans `etc/apt/trusted.gpg.d` de la racine | couche `999a0ae4` |
| `-security` consommé ? | **non, par aucune chaîne deb** : `prefetch-deb` refuse tout instantané hors `http://snapshot.debian.org/archive/debian/…` ([`prefetch-deb.signee.yaml`](../auto-amorcage/taches/prefetch-deb.signee.yaml), ligne 53) et ne lit que `dists/trixie` (lignes 69 à 88). Limite déjà écrite pour trixie ([06, `s1-predictions.md`](../../06-deb-sbuild/resultats/s1-predictions.md), ligne 39) et pour le relevé bookworm ([`d12-releve-predictions.md`](d12-releve-predictions.md), ligne 105). Les autres mentions de `-security` dans 06, 07d et 16 sont des trousseaux et les sources de l'hôte (`s6b`) | `grep -rn` sur les trois briques, sans troncature |
| entrée nodejs au doc 04 | **aucune** (`grep -i nodejs` : 0 ligne), ni pour le nodejs de trixie en service (06, 07d) | lecture du dépôt |
| entrée « Debian » comme distribution au doc 04 | aucune ligne propre trouvée : la ligne 195 (196 depuis l'inscription de bookworm) vise l'image `debian:trixie-…-slim`, `projects.tsv` n'a que « images Debian » (ligne 90) ; lecture par extraits, non exhaustive | lecture du dépôt |
| `dpkg-deb` sur l'hôte | `/usr/bin/dpkg-deb`, 1.23.7 | `command -v` |

Ce que ces lectures ne disent pas : la durée du support de bookworm, qui le corrige depuis la 12.15, et si nodejs y est couvert. « 12.15 est la dernière version ponctuelle » serait une interprétation, non une mesure.

## Relevé proposé (à l'accord nommé)

Deux hôtes : `snapshot.debian.org` et `nodejs.org`. Requêtes GET avec les fonctions de [`d12-releve.sh`](../d12-releve.sh) (`lire` : une redirection au plus, vers le même hôte ; `signes` et `statuts` : identifiants seulement, jamais GOODSIG ni uid). Script `d12-sante.sh` écrit après l'accord, commité, relu, puis lancé.

Ordre : S1 d'abord, car les correctifs d'une `oldstable` passent par `-security`, y compris pour les deux paquets lus en S2 et S3. **Arrêt par requête** : un écart de S1 n'annule ni S2 ni S3 (alors pris dans `main`, contrôlés contre l'index déjà signé, et notés « peut-être périmés »), ni S4.

| # | Requête | Contrôle | Ce qu'on lit |
|---|---|---|---|
| S1 | `snapshot.debian.org/archive/debian-security/20261207T000000Z/dists/bookworm-security/InRelease`, puis `…/main/binary-amd64/Packages.xz` | au moins un signataire valide, **aucun hors des clés `*-security` de la graine** (les trois au trousseau, empreintes relues dans les fichiers) ; sha256 et taille de `Packages.xz` lus dans l'`InRelease` | `Date` de l'`InRelease` ; versions de nodejs, `debian-security-support` et `distro-info-data` ; **nombre de paquets binaires de `-security` plus récents que `main`** (`dpkg --compare-versions`, sans requête de plus) |
| S2 | `debian-security-support` : depuis `archive/debian-security/20261207T000000Z/pool/…` si S1 en montre une version plus récente que `main` (sha256 lu dans le `Packages` signé de S1), sinon `archive/debian/20261105T000000Z/pool/main/d/debian-security-support/debian-security-support_12+2026.06.30_all.deb` (sha256 de l'index de `main`) | sha256 égal à celui de l'index signé | `dpkg-deb -c` d'abord (noms des fichiers lus, non présumés), puis les listes de support restreint et de fin de support pour deb12 : nodejs y est-il ? (numéros de ligne cités, pas le texte) |
| S3 | `distro-info-data` : même règle (`-security` si plus récent, sinon `…/pool/main/d/distro-info-data/distro-info-data_0.58+deb12u7_all.deb`) | idem | ligne `bookworm` de `debian.csv` : colonnes `eol`, `eol-lts`, `eol-elts` (en-tête lu dans le fichier) |
| S4 | `nodejs.org/dist/index.json` | aucune signature (fichier non signé) : lecture de dates seulement | date de la dernière 18.x ; ligne de la 20.x (trixie) relevée sans requête de plus |

Au plus 6 requêtes (S1 : 2 ; S2 et S3 : 1 chacune, sur l'une des deux archives ; S4 : 1), plus une redirection par requête vers le même hôte. Écarté : `security-tracker.debian.org` (lourd, aucun choix n'en dépend à ce stade).

Commandes locales : `gpgv` avec `--homedir` et `--keyring` explicites sous `~/.cache/supply-chain-poc/16/sante/`, `xz -d`, `sha256sum`, `dpkg-deb -c` et `dpkg-deb -x` dans un dossier neuf, `dpkg --compare-versions`, `python3 -I` pour `index.json`. Tout sous `~/.cache/supply-chain-poc/16/sante/`, effacé après usage (`find` sur chemin littéral). Aucune écriture dans le cluster ni dans Zot.

## Prédictions

| # | Prédiction | Nature |
|---|---|---|
| P1 | S1 : au moins un signataire valide, aucun hors des clés `*-security` de la graine ; sha256 et taille de `Packages.xz` conformes. S2 et S3 : sha256 conformes | attendu |
| P2 | S1 : `-security` porte une version de nodejs **plus récente** que `deb12u2` | extrapolation |
| P3 | S1 : au moins un paquet de `-security` plus récent que `main` (bookworm encore corrigé après la 12.15) | extrapolation |
| P4 | S3 : la ligne `bookworm` porte une date `eol` **antérieure** au 2026-12-07 et une date `eol-lts` **postérieure** | extrapolation (dates à lire, non connues) |
| P5 | S2 : nodejs figure dans la liste de support restreint | extrapolation |
| P6 | S4 : dernière 18.x publiée **il y a plus de 12 mois** (nodejs 18 remplit le critère littéral « Risqué » en amont) | extrapolation |
| P7 | aucune trace hors `16/sante/` ; dossier effacé ; seuls les deux hôtes contactés | attendu |

## Résultat → verdict proposé (à poser ensuite : bookworm d'abord, nodejs 18 dans un second envoi)

| Résultat | bookworm | nodejs 18 |
|---|---|---|
| `eol-lts` postérieur, P3 vraie, nodejs **absent** des deux listes, P2 vraie | « À surveiller, chemin critique », par précédent de dnf 4 (corrections mesurées par P3) ; retour à « Risqué » à la date `eol-lts` | « À surveiller, chemin critique », par précédent de dnf 4 ; **réserve** : le build ne lit que `main`, les correctifs de `-security` ne sont pas consommés |
| nodejs dans la liste de support restreint | idem | précédent de dnf 4 **non tenu** dans sa lettre (corrections restreintes) : question à part, verdict à justifier ; Node amont serait un nouveau choix, non proposé ici |
| nodejs dans la liste de fin de support pour deb12 | idem | « Risqué » : interdit ; bookworm ne se construit plus sans changer la source de nodejs (question à part) |
| P2 fausse (rien de plus récent pour nodejs dans `-security`) | sans effet | pas de correction mesurée pour nodejs : le précédent de dnf 4 n'est pas établi, question à part |
| P6 fausse (une 18.x de moins de 12 mois) | sans effet | l'amont ne remplit pas le critère littéral : jugement sur les critères ordinaires du §1, question à part |
| `eol` non dépassé (bookworm encore sous l'équipe de sécurité) | « À surveiller » ou « Sain » à proposer, question à part | selon les lignes ci-dessus |
| `eol-lts` dépassé ou absent, ou P3 fausse | « Risqué » proposé (plus aucune correction libre mesurée) : la cible Debian 12 est à revoir avec le propriétaire | sans objet |
| un contrôle de P1 en écart | la requête en écart n'est pas jugée ; les autres le sont, avec la limite | idem |
| autre combinaison | aucun verdict proposé : question à part | idem |

## Limites écrites d'avance

- **`-security` non consommé** : vrai pour trixie comme pour bookworm. Pour une `oldstable` dont `main` est figé, les correctifs n'arrivent que par `-security`. L'ajouter changerait la liste L1 (141 paquets) et les copies figées de T. **Ce prix se pose avec le verdict de nodejs, avant T.**
- **Même trou pour trixie** : ni nodejs de trixie ni trixie comme distribution n'ont d'entrée au doc 04. S4 lit la ligne 20.x sans requête de plus, mais aucun verdict pour trixie n'est proposé ici sans question.
- **Dates de support** : aucune n'est écrite de mémoire ; toutes viendront de S3 (Debian, chaîne signée) ou resteront « non mesurées ».
- **S4 non signé** : `index.json` de nodejs.org ne porte aucune signature ; il ne sert qu'aux dates.
- **Local seul** (sans relevé) : les deux bras restent non mesurés ; aucun verdict ne pourrait s'appuyer sur une mesure archivée.

## Accord

« Relevé S1-S4 (Reco.) », verbatim, réponse reçue à 2026-12-07T11:05:37Z à la question posée à 11:04:32Z (deux hôtes, six GET au plus, commandes locales sous `~/.cache/supply-chain-poc/16/sante/`). Recommandation validée par le conseiller avant la question (relecture après `8543c219` ; retouches de `484241e1` non relues).

Script [`d12-sante.sh`](../d12-sante.sh) écrit après l'accord (`f4fad29d`), relu par le conseiller après `f4fad29d`, retouché : deux étapes (`reseau`, seule à faire des requêtes ; `lecture`, hors réseau et rejouable), listes de S2 lues comme des motifs, cas « non établie », strophe unique pour S2 et S3, statuts `EXPKEYSIG`, `REVKEYSIG` et `EXPSIG` comptés. Retouches non relues.

Écart avec la question : le dossier `16/sante/` est **gardé jusqu'aux questions de verdict**, puis effacé (la question disait « effacé après ») ; P7 sera jugée à l'effacement.

## Résultat (2026-12-07)

Étape `reseau` : 11:12:51Z à 11:12:53Z, code 0, 16 cas, 0 écart ([journal](d12-sante-reseau.log)). Étape `lecture` : 11:12:57Z à 11:13:01Z, code 0 ([journal du passage 1](d12-sante-lecture-passage1.log)).

| # | Résultat | Mesure |
|---|---|---|
| P1 | **tenue** | S1 signé par deux clés de la graine : `bookworm-security` (`05AB9034…`) et `bullseye-security` (`AC530D52…`), lues dans les fichiers ; aucun autre statut. `Suite: oldstable-security`, `Date: Sun, 06 Dec 2026 14:53:04 UTC`, `Valid-Until` au 13/12. sha256 et taille de `Packages.xz` conformes. S2 et S3 : sha256 égaux à l'index de `main` (aucun des deux n'a de version dans `-security`) |
| P2 | **tenue** | nodejs et libnode108 : `18.20.4+dfsg-1~deb12u3` dans `-security`, `deb12u2` dans `main` |
| P3 | **tenue** | 3 119 couples (paquet, version) dans `-security` : 1 174 plus récents que `main`, 271 absents de `main`. Corrections publiées après le gel de `main`, sans date par paquet |
| P4 | **tenue** | `debian.csv` (ligne `bookworm`) : `eol` 2026-07-11, `eol-lts` 2028-06-30, `eol-elts` 2033-06-30. Lu dans `distro-info-data 0.58+deb12u7` de `main`, figé au 11/07/2026 : une révision plus récente de ces dates ne serait pas vue |
| P5 | **non tenue** | nodejs **absent** de `security-support-limited` (32 entrées ; deux seules à motif, `golang.*` et `rust.*`, qui ne couvrent nodejs dans aucune lecture) et de `security-support-ended.deb12`. Seule entrée nodejs : `security-support-ended.deb9`, ligne 19 (Debian 9, sans objet) |
| P6 | **tenue** | dernière 18.x : v18.20.8 du 2025-03-27 (620 jours) ; dernière 20.x : v20.20.2 du 2026-03-24 (258 jours) |
| P7 | partie réseau **tenue** ; effacement **fait** ; traces **non mesurées** | deux hôtes, 5 requêtes de premier rang (6 au plus), 4 redirections vers le même hôte, 0 erreur de curl. `16/sante/` effacé le 07/12 à 12:16:44Z, après L1b, son dernier lecteur ; l'index de `-security` a d'abord été copié sous `16/d12/bookworm-security/` pour L2, sha256 égaux. « Aucune trace hors de `16/sante/` » n'a pas été contrôlé par `d12-sante.sh` ([L1b](d12-l1b-predictions.md)) |

**Écart** : P5, une extrapolation, est fausse. Debian ne restreint pas le support de nodejs dans bookworm, et `-security` en porte une correction (`deb12u3`).

**Ligne de la table résultat → verdict** : la première. `eol-lts` est postérieur, P3 est vraie, nodejs est absent des deux listes et P2 est vraie.
- **bookworm** : « À surveiller, chemin critique », par précédent de dnf 4, avec un retour à « Risqué » le 2028-06-30.
- **nodejs 18** : « À surveiller, chemin critique », par précédent de dnf 4, avec une réserve : le build ne lit que `main` (`deb12u2`), donc la correction `deb12u3` n'est pas consommée.
- Ce sont des propositions, à poser au propriétaire.

**Limites**
- « Par qui » n'est pas mesuré : `eol` est dépassé, mais le relevé ne dit pas quelle équipe publie dans `-security`.
- Le script lit le premier champ des listes comme un motif glob, alors que les deux motifs de la liste restreinte ont une forme d'expression régulière. Le contrôle à la main (aucune entrée ne contient « node ») couvre les deux lectures.
- La 20.x de trixie est relevée, sans verdict.

## Second passage de la lecture (2026-12-07, 11:19:04Z à 11:19:08Z, code 0)

Hors réseau, sur le dossier gardé ; script retouché en `7b2e36b8` (non relu) ; [journal](d12-sante-lecture.log), le premier gardé sous [`d12-sante-lecture-passage1.log`](d12-sante-lecture-passage1.log). P2 à P6 inchangées.

- **Chroot bookworm (L1)** : sur 141 paquets, 39 ont une version dans `-security`, dont **18 plus récentes que `main`**. Ce sont `apt`, `libapt-pkg6.0`, `liblzma5`, `xz-utils`, les quatre paquets PAM, `libpcre2-8-0`, `perl`, `perl-base`, `perl-modules-5.36`, `libperl5.36`, `libssl3` (3.0.20 → 3.0.22), `libzstd1`, `linux-libc-dev`, `patch` et `zlib1g`. Le build les prendrait dans `main`, sans ces corrections. Les dépendances de build hors chroot ne sont pas couvertes (jalon L2).
- **Motifs de S2** : la lecture en expression régulière ancrée donne le même résultat que la lecture en motif glob. Seule entrée nodejs : `security-support-ended.deb9`, ligne 19. Les messages « invalid regular expression » viennent du fichier `check-support-status.hook`, du shell lu à tort comme une liste ; ils sont sans effet sur le compte.
