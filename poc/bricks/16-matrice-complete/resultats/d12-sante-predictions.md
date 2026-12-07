# Brique 16, Debian 12 : santé de bookworm et de nodejs 18 (plan et prédictions, à sec)

Écrit le 2026-12-07 (11:00:41Z, `date -u` avant l'écriture), sur « continue » : préparation à sec, sans requête externe ni commande `kubectl`. Rien n'est lancé ; le relevé demande un accord nommé (hôtes listés ci-dessous).

## Pourquoi, et avant quoi

- Le [dessin](d12-dessin.md), ligne 136 : aucun verdict au doc 04 pour bookworm (`oldstable`) ni pour nodejs 18. Le jalon T signe et écrit dans Zot avant tout build : la question vient **avant T**.
- nodejs est sur le chemin : `Build-Depends: debhelper-compat (= 13), nodejs` ([`poc/packaging/debian/control`](../../../packaging/debian/control), ligne 5 ; même ligne dans la copie de la 07d).

## Grille : le précédent de dnf 4

Doc 04, ligne 140 (dnf 4, brique 05) :
- dnf 4 **remplit au sens littéral le critère « Risqué »** en amont (aucune release depuis plus de 12 mois) ;
- il est admis « À surveiller, chemin critique, par décision du propriétaire » parce que la distribution le reconstruit et le corrige encore ;
- il **retourne à « Risqué »** si la distribution cesse de le reconstruire.

Deux bras donc :
- **nodejs 18** se juge sur les deux : l'amont (date de la dernière 18.x) et la distribution (Debian corrige-t-elle encore nodejs dans bookworm ?) ;
- **bookworm** se juge sur le second seul : Debian corrige-t-elle encore bookworm, par qui, jusqu'à quand.

Autre issue prévue : « Sans entrée » (§1 du doc 04, ligne 24 : l'outil de distro sous le processus de sécurité de la distro ; précédent d'osbuild, admis sans entrée le 05/12).

## Lectures locales faites (sans réseau)

| Lecture | Valeur | Source |
|---|---|---|
| bookworm `main` | `Suite: oldstable`, `Version: 12.15`, `Date: Sat, 11 Jul 2026 10:16:37 UTC` | `InRelease` de l'instantané `20261105T000000Z`, signatures vérifiées ([`d12-releve-reseau.log`](d12-releve-reseau.log), lignes 6 à 15) |
| nodejs dans `main` | `18.20.4+dfsg-1~deb12u2` | `Packages` du même instantané |
| `debian-security-support` dans `main` | `1:12+2026.06.30`, sha256 `d3be827b…` (lu dans l'index) | idem |
| `distro-info-data` dans `main` | `0.58+deb12u7`, sha256 `f015ac69…` (lu dans l'index) | idem |
| dates de support (`debian.csv`) | **absentes** de la racine et du chroot trixie de la graine `627a3614` | `tar -t` des couches `999a0ae4` et `afb00709` |
| clé de `bookworm-security` | `debian-archive-bookworm-security-automatic.asc` présente dans `etc/apt/trusted.gpg.d` de la racine | couche `999a0ae4` |
| `-security` consommé ? | **non, par aucune chaîne deb** : `prefetch-deb` ne lit que `dists/trixie` de `archive/debian` ([`prefetch-deb.signee.yaml`](../auto-amorcage/taches/prefetch-deb.signee.yaml), lignes 69 à 88) ; aucune mention de `debian-security` dans les briques 06, 07d et 16 | lecture du dépôt |
| entrée nodejs ou Debian (distribution) au doc 04 | **aucune**, ni pour le nodejs de trixie en service (06, 07d), ni pour trixie comme distribution ; `projects.tsv` n'a que « images Debian » (ligne 90) | lecture du dépôt |

Ce que ces lectures ne disent pas : la durée du support de bookworm, qui le corrige depuis la 12.15, et si nodejs y est couvert. « 12.15 est la dernière version ponctuelle » serait une interprétation, non une mesure.

## Relevé proposé (à l'accord nommé)

Deux hôtes : `snapshot.debian.org` et `nodejs.org`. Requêtes GET avec les fonctions de [`d12-releve.sh`](../d12-releve.sh) (`lire` : une redirection au plus, vers le même hôte ; `signes` et `statuts` : identifiants seulement). Script `d12-sante.sh` écrit après l'accord, commité, relu, puis lancé.

| # | Requête | Contrôle | Ce qu'on lit |
|---|---|---|---|
| S1 | `snapshot.debian.org/archive/debian/20261105T000000Z/pool/main/d/debian-security-support/debian-security-support_12+2026.06.30_all.deb` | sha256 égal à celui de l'index signé | listes `security-support-limited` et `security-support-ended.deb12` : nodejs y est-il ? |
| S2 | `…/20261105T000000Z/pool/main/d/distro-info-data/distro-info-data_0.58+deb12u7_all.deb` | idem | ligne `bookworm` de `debian.csv` : colonnes `eol`, `eol-lts`, `eol-elts` |
| S3 | `snapshot.debian.org/archive/debian-security/20261207T000000Z/dists/bookworm-security/InRelease`, puis `main/binary-amd64/Packages.xz` | signataire lu dans la clé `bookworm-security` de la graine (empreinte relue dans le fichier, jamais supposée) ; sha256 et taille de `Packages.xz` lus dans l'`InRelease` | version de nodejs et de `debian-security-support` dans `-security`, `Date` de l'`InRelease` |
| S4 | `nodejs.org/dist/index.json` | aucune signature (fichier non signé) : lecture de dates seulement | date de la dernière 18.x ; ligne de la 20.x (trixie) relevée sans requête de plus |

Écarté : `security-tracker.debian.org` (lourd, aucun choix n'en dépend à ce stade).

Les `.deb` sont ouverts par `dpkg-deb -x` dans un dossier neuf sous `~/.cache/supply-chain-poc/16/sante/`, effacé après usage (`find` sur chemin littéral). Aucune écriture dans le cluster ni dans Zot.

## Prédictions

| # | Prédiction | Nature |
|---|---|---|
| P1 | S1 à S3 : sha256, tailles et signatures conformes ; S3 signé par la clé `bookworm-security` de la graine seule | attendu |
| P2 | S2 : la ligne `bookworm` porte une date `eol` **antérieure** au 2026-12-07 et une date `eol-lts` **postérieure** | extrapolation (dates à lire, non connues) |
| P3 | S1 : nodejs figure dans `security-support-limited` (support restreint) | extrapolation |
| P4 | S3 : `-security` porte une version de nodejs **plus récente** que `deb12u2` | extrapolation |
| P5 | S4 : dernière 18.x publiée **il y a plus de 12 mois** (nodejs 18 remplit le critère littéral « Risqué » en amont) | extrapolation |
| P6 | aucune trace hors `16/sante/` ; dossier effacé ; seuls les deux hôtes contactés | attendu |

## Résultat → verdict proposé (à poser ensuite, bookworm d'abord, nodejs 18 dans un second envoi)

| Résultat | bookworm | nodejs 18 |
|---|---|---|
| `eol-lts` postérieur, nodejs **absent** des deux listes, version plus récente dans `-security` | « À surveiller, chemin critique », par précédent de dnf 4 ; retour à « Risqué » à la date `eol-lts` | « À surveiller, chemin critique », par précédent de dnf 4 ; **réserve** : le build ne lit que `main`, les correctifs de `-security` ne sont pas consommés |
| nodejs dans `security-support-limited` | idem | précédent de dnf 4 **non tenu** dans sa lettre (corrections restreintes) : question à part, verdict à justifier ; Node amont serait un nouveau choix, non proposé ici |
| nodejs dans `security-support-ended.deb12` | idem | « Risqué » : interdit ; bookworm ne se construit plus sans changer la source de nodejs (question à part) |
| `eol-lts` dépassé ou absent | « Risqué » (plus aucune correction libre) : la cible Debian 12 est à revoir avec le propriétaire | sans objet |
| un contrôle de P1 en écart | arrêt, rien n'est jugé | arrêt |

## Limites écrites d'avance

- **`-security` non consommé** : vrai pour trixie comme pour bookworm. Pour une `oldstable` dont `main` est figé, les correctifs n'arrivent que par `-security`. L'ajouter changerait la liste L1 (141 paquets) et les copies figées de T : prix à poser à part, pas dans ce relevé.
- **Même trou pour trixie** : ni nodejs de trixie ni trixie comme distribution n'ont d'entrée au doc 04. Le relevé S4 lit la ligne 20.x sans requête de plus, mais aucun verdict pour trixie n'est proposé ici sans question.
- **Dates de support** : aucune n'est écrite de mémoire ; toutes viendront de S2 (Debian, chaîne signée) ou resteront « non mesurées ».
- **S4 non signé** : `index.json` de nodejs.org ne porte aucune signature ; il ne sert qu'aux dates.
