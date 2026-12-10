# Brique 16, Ubuntu 24.04 : santé de noble, de son nodejs et des outils de A (jalon SA, prédictions à sec)

Ce document a été écrit le 10/12/2026, à partir de 22:16:26Z (`date -u`), après le « continue » du propriétaire de 22:12:40Z (journal de la session), qui a suivi le dessin. Ce « continue » ne vaut que la préparation à sec.

**Rien n'a été lancé** : aucune requête externe, aucun script écrit. Le relevé demande un accord nommé. Le conseiller a relu l'orientation avant l'écriture.

Ce jalon suit le [dessin](u24-dessin.md), jalon SA, qui vient avant T. Le modèle est [`d12-sante-predictions.md`](d12-sante-predictions.md), et la grille celle de [`verdict-d12.md`](verdict-d12.md).

## Grille : le précédent de dnf 4, comme pour bookworm

Doc 04, ligne 140. Un composant qui remplit en amont le critère « Risqué » est admis « À surveiller, chemin critique » **si la distribution le reconstruit et le corrige encore, et que ces corrections sont mesurées**. Il retourne à « Risqué » si elle cesse de le faire. On compte deux bras : l'amont, et la distribution.

**L'archive publique ne porte aucun champ de support.** Il n'y a pas de ligne `Supported:` dans les index de `noble/main`, `noble/universe` ni `noble-security/universe` (lu le 10/12). SA ne peut donc juger que ce que l'archive montre. La politique écrite d'Ubuntu pour `universe` n'est **pas lue** et reste hors du relevé. Une correction distribuée hors de l'archive publique (abonnement, ESM) ne serait **pas vue**.

## Lectures locales faites (sans réseau)

Toutes ces valeurs viennent des huit index vérifiés du relevé, sauf mention contraire. **Elles ont été lues à la main le 10/12, et aucun journal ne les porte.** Elles seront recalculées et archivées par l'étape `lecture` du script (hors réseau, rejouable), avec la ligne du csv de l'hôte, **quel que soit le choix** (« Local seul » compris).

| Lecture | Valeur |
|---|---|
| Corrections dans `noble-security`, `main` | 6 552 paquets binaires, issus de 492 sources : 4 562 absents de `noble`, 1 990 dans une version différente |
| Corrections dans `noble-security`, `universe` | 6 061 paquets binaires, issus de 796 sources : 893 absents de `noble`, 5 168 dans une version différente. **`universe` reçoit donc des corrections de sécurité dans l'archive publique**, pour une partie de ses sources |
| Source `nodejs` | binaires `nodejs`, `libnode109`, `libnode-dev` et `nodejs-doc`, tous en `18.19.1+dfsg-6ubuntu5`, dans `noble/universe` **seulement**. **Aucun paquet de cette source** dans `-updates`, `-security` ni `-backports` |
| nodejs, amont | dernière 18.x : v18.20.8 du 2025-03-27, lue le 07/12 dans `index.json` de nodejs.org, non signé ([`d12-sante-lecture.log`](d12-sante-lecture.log), ligne 88). Au 10/12/2026, cela fait **623 jours** (recalculé) |
| Usage de nodejs dans le build | `cd web && node build.mjs` ([`debian/rules`](../debian12/packaging/debian/rules), ligne 18) : nodejs exécute le script de build de l'interface web |
| Verdict de nodejs 18 inscrit le 07/12 | son objet est le « paquet Debian `18.20.4+dfsg-1~deb12u2` de `main`, `deb12u3` dans `-security` ; dépendance de build du deb sur bookworm » (doc 04, ligne 153). Son bras « distribution » s'appuie sur la correction `deb12u3` ([`verdict-d12.md`](verdict-d12.md), lignes 107 à 118) et **ne se transpose pas** au nodejs de noble |
| Outils de A, sous « noble + security » | mmdebstrap 1.4.3-6 (`noble/universe`, **aucune correction dans aucune poche**) ; sbuild 0.85.7 (`noble/main`). sbuild a **une correction mesurée**, 0.85.10 dans `-updates`, que les poches choisies ne prennent pas : c'est la réserve de bookworm (« corrections non consommées »), pas une absence ; apt 2.8.4ubuntu0.1 et dpkg 1.22.6ubuntu6.6 (`noble-security/main`, corrigés) |
| Doc 04, amonts des outils | mmdebstrap « À surveiller », avec la mention « Paquet Debian épinglé » (ligne 167) ; sbuild « À surveiller » (ligne 166). Ces deux verdicts portent sur l'amont et sur les paquets de Debian, pas sur les copies d'Ubuntu |
| Dates de support, lues **sur l'hôte** | `/usr/share/distro-info/ubuntu.csv` du paquet `distro-info-data` 2026.10.12-0ubuntu0.26.04.1 de l'hôte : en-tête `version,codename,series,created,release,eol,eol-server,eol-esm,eol-legacy`, ligne `24.04 LTS` : `eol` **2029-05-31**, `eol-server` 2029-05-31, `eol-esm` 2034-04-25, `eol-legacy` 2039-04-28. **Limite** : seul le système de l'hôte en répond, comme pour la clé d'archive (J2, partie A) |

## La ligne de nodejs, écrite avant tout relevé

Les deux bras sont **déjà mesurés**, et aucun relevé réseau ne les changerait :

- **Amont** : la ligne 18.x est sans release depuis 623 jours. Elle remplit le critère « Risqué » lu par ligne de version, comme pour bookworm.
- **Distribution** : **aucune correction** de la source `nodejs` dans l'archive publique de noble depuis la sortie (`release` le 2024-04-25, soit 959 jours), sur les quatre poches.

**Ce qui est établi : l'option « À surveiller, par précédent de dnf 4 » n'a plus son appui pour le nodejs de noble.** C'est la ligne « P2 fausse » de la table de bookworm : « pas de correction mesurée pour nodejs : le précédent de dnf 4 n'est pas établi, question à part ».

Les autres options restent à poser, et aucune n'est recommandée ici :
- **« Sans entrée »**, comme le nodejs de trixie aujourd'hui ([`verdict-d12.md`](verdict-d12.md), ligne 123). Elle dépend du §1 du doc 04 (ligne 24 : l'absence d'un critère « n'est pas bloquante si le processus sécurité de la distro s'applique ») et donc du régime de sécurité de `universe`, **non lu** ;
- **« Risqué »**, qui interdirait le nodejs de noble ;
- **les sorties écrites le 07/12** ([`verdict-d12.md`](verdict-d12.md), lignes 116 à 118) : retirer la cible, ou mettre dans le chroot un Node amont d'une ligne maintenue, comme Go amont. Ce dernier choix est neuf et n'a jamais été évalué.

## Relevé proposé (à l'accord nommé)

**Un seul hôte, `snapshot.ubuntu.com`, et un seul fichier** :

- **S1** : `https://snapshot.ubuntu.com/ubuntu/20261210T000000Z/pool/main/d/distro-info-data/distro-info-data_2026.10.12-0ubuntu0.24.04.1_all.deb`, soit 7 836 octets. Le sha256 et la taille sont lus par le script dans l'index vérifié de `noble-security/main`, jamais recopiés.
- **Requêtes** : deux au plus (une redirection, vers le même hôte seulement). C'est un **accord neuf** : le reste des 24 requêtes du relevé ne se reporte pas.
- **Commandes locales** : `sha256sum`, `stat`, puis `dpkg-deb -c` (pour lire les noms de fichiers, pas les présumer) et `dpkg-deb -x` dans un dossier neuf. On lit la ligne `noble` de `ubuntu.csv`, avec l'en-tête lu dans le fichier, et on compare le fichier entier à celui de l'hôte (sha256).
- **Dossier** : `~/.cache/supply-chain-poc/16/u24-sante`, créé avant toute redirection. Il est **gardé jusqu'aux questions de verdict**, puis effacé par `find <chemin littéral> -delete`.
- **Rien d'autre** : ni nodejs.org, ni page de politique d'Ubuntu, ni `kubectl`, ni VM, ni Zot.
- **Ce qu'achète le relevé** : aucune ligne de la table « résultat → verdict » ne change, sauf si le csv diffère de celui de l'hôte. Le gain, c'est une source des dates **figée par sha256 à T et rejouable**, au lieu de l'état du système de l'hôte.
- **Avant la poussée** : la révision du `distro-info-data` de l'hôte (2026.10.12-0ubuntu0.26.04.1) entre dans ce fichier public. Elle est signalée à la liste d'avant-poussée.

## Prédictions

| # | Prédiction | Confiance |
|---|---|---|
| SA1 | Le `.deb` est servi. Son sha256 et sa taille égalent ceux de l'index vérifié | haute |
| SA2 | Seul `snapshot.ubuntu.com` est joint, en deux requêtes au plus, sans erreur de curl | haute |
| SA3 | Le `ubuntu.csv` du `.deb` est **identique** à celui de l'hôte, puisque la version amont est la même (2026.10.12). Les révisions Ubuntu diffèrent (24.04 et 26.04) | moyenne |
| SA4 | La ligne `noble` porte un `eol` postérieur au 10/12/2026 | haute (2029-05-31 sur l'hôte) |

## Résultat → verdict proposé (écrit avant la lecture)

Un verdict par envoi : **noble d'abord, puis nodejs, puis les outils si un additif s'impose.**

| Résultat | noble (distribution) | nodejs de noble | outils (mmdebstrap 1.4.3, sbuild 0.85.7) |
|---|---|---|---|
| SA1 à SA4 tenues | « À surveiller », « Sain » ou « sans entrée » (comme trixie aujourd'hui) à proposer. L'archive mesure des corrections (`-security`, 492 sources en `main`) ; `eol` en 2029. Le choix se fera dans la grille de la question | l'appui du précédent de dnf 4 manque (voir plus haut) : question à poser sur les options listées | mmdebstrap : aucune correction dans l'archive. sbuild : une correction dans `-updates`, non consommée. Les verdicts d'amont existent (lignes 166 et 167). La question sera de savoir si un additif est nécessaire pour les copies d'Ubuntu, ou si l'on reste « sans entrée » par le §1 (ligne 24), selon le précédent d'osbuild |
| SA3 non tenue (csv différent) | les dates du `.deb` font foi (chaîne de l'archive) ; l'écart est consigné | sans effet | sans effet |
| SA4 non tenue | « Risqué » proposé : la cible est à revoir | sans objet | sans objet |
| S1 non servi | dates de l'hôte seules, avec leur limite | sans effet | sans effet |

## Limites écrites d'avance

- Ce qu'Ubuntu corrigerait hors de l'archive publique n'est pas vu.
- La politique écrite de `universe` n'est pas lue.
- Une correction de nodejs ou de mmdebstrap publiée **après T** ne serait pas vue. T reste `20261210T000000Z`.
- `index.json` de nodejs.org n'est pas signé (07/12). Il ne sert qu'aux dates.

## Accord, script et bancs

- **Accord** : « Relevé SA (Reco.) », verbatim. Question à 2026-12-10T22:20:18Z, réponse à 22:20:31Z (journal de la session). L'autre choix était « Local seul ».
- **Script** : [`u24-sante.sh`](../u24-sante.sh), écrit après l'accord (`f576772b`). Deux étapes : `reseau`, protégée par une garde `ACCORD`, et `lecture`, hors réseau et rejouable.
- **Retouches après la relecture du conseiller** (après `f576772b`) :
  - arrêt avant toute requête si la strophe de `distro-info-data` est ambiguë ;
  - les redirections non suivies sont comptées et nommées dans la section des hôtes.
- **Bancs hors réseau** (scratchpad, `unshare -rn`, sur la version `f576772b`, dossier effacé ensuite) :
  - `reseau`, avec une doublure de curl qui sert un faux `.deb` : 2 KO (sha256, taille) et extraction refusée, 1 requête ;
  - `lecture` à blanc : mesures locales recalculées, égales à celles lues à la main ; SA3 et SA4 « non établies » sans `.deb`.
- **Issue d'un 5xx ou d'un 000, écrite avant le lancement** : aucune relance, puisque l'accord ne nomme pas de reprise. `lecture` tourne alors sur les dates de l'hôte, avec leur limite. Une reprise ferait l'objet d'une question à part. Une redirection vers un autre hôte n'est pas suivie ; son nom est noté pour cette question.

## Résultats du 10/12/2026

| Étape | Journal | Heures (UTC) | Code |
|---|---|---|---|
| `reseau` | [`u24-sante-reseau.log`](u24-sante-reseau.log) | 22:23:30Z à 22:23:36Z | 1 |
| `lecture` | [`u24-sante-lecture.log`](u24-sante-lecture.log) | 22:23:44Z à 22:23:45Z | 0 |

- **`snapshot.ubuntu.com` a répondu 503** sur le seul fichier demandé. Le corps (108 octets, gardé dans le cache, hors de git, lu sans réseau) est une page générique : « 503 Service Unavailable, No server is available to handle this request ». Rien ne le lie au fichier ou à l'horodatage. Comme écrit avant le lancement, **il n'y a pas eu de relance**.
- **L'index revérifié hors réseau est conforme** : `VALIDSIG` par la clé de J2, sha256 et taille de `Packages` égaux à l'`InRelease`, une seule strophe de `distro-info-data`.

| N° | Résultat |
|---|---|
| SA1 | **Non établie** : le `.deb` n'a pas été servi (503). |
| SA2 | **Tenue** : une requête, vers `snapshot.ubuntu.com` seulement, sans redirection ni erreur de curl. |
| SA3 | **Non établie** : il n'y a pas de csv du `.deb` à comparer. |
| SA4 | **Non établie par l'archive.** Sur l'hôte seul, `eol` est au 2029-05-31 (en-tête lu dans le fichier). |

**Mesures locales archivées** par `lecture` : elles sont égales à celles lues à la main plus haut. On y trouve les corrections de `noble-security` (492 et 796 sources), la source `nodejs` présente dans `noble/universe` seulement, mmdebstrap 1.4.3 seul, sbuild 0.85.7 avec 0.85.10 dans `-updates`, et la ligne `noble` du csv de l'hôte.

**Historique des 5xx de cet hôte le 10/12** : 502 et 500 à 21:03Z (relevé), puis tout en 200 de 21:11Z à 21:13Z (reprise), puis 503 à 22:23Z. Sa disponibilité est intermittente ; la cause n'est pas établie.

## Reprise de S1 proposée (à sec, avant la question)

- **Périmètre** : le même hôte, le même horodatage T, le même fichier. Deux requêtes au plus, comptées à part de celle qui a déjà été faite.
- **Une seule tentative** : si elle rend un 5xx ou un 000, les dates de l'hôte font foi, avec leur limite, sans troisième essai.
- **Avant toute requête** : le corps du 503 est mis de côté sous un autre nom, pour ne pas être écrasé, et l'index est revérifié hors réseau.
- **Journaux** : `u24-sante-reprise.log`, neuf. Celui de `lecture` est renommé en `-passage1.log` avant de rejouer l'étape.
- **Ce qu'elle achète** : aucune ligne de la table des verdicts ne change, sauf si le csv diffère de celui de l'hôte. Le gain, c'est une source des dates figée par sha256 à T.

## Reprise de S1 : accord, script, banc

- **Accord** : « Reprendre S1 (Reco.) », verbatim. Question à 2026-12-10T22:25:54Z, réponse à 22:26:20Z (journal de la session). L'autre choix était « Dates de l'hôte ».
- **Script** : étape `reprise` de [`u24-sante.sh`](../u24-sante.sh), écrite en `c7ce2511`.
- **Banc hors réseau** (scratchpad, `unshare -rn`, sur `c7ce2511`, dossier effacé ensuite) : une doublure de curl répond 503. Résultat : arrêt, 1 requête comptée à part (2 en tout), corps du relevé mis de côté (`-releve`) et nouveau corps gardé, aucune extraction, code 1.
- **Issues écrites avant le lancement** :
  - **5xx ou 000** : on s'arrête. Les dates de l'hôte font foi, avec leur limite, sans troisième essai.
  - **404, ou redirection vers un autre hôte** : aucune requête de plus, et les dates de l'hôte servent avec leur limite. Le fait (404 à T, ou nom de l'hôte de redirection) est consigné et porté au propriétaire, **sans être classé « incident passager »** : aucun fichier de `pool/` n'a encore été servi par cet hôte.
  - **`.deb` servi et conforme** : le journal de `lecture` est renommé en `-passage1.log`, et l'étape est rejouée. La branche qui lit le csv du `.deb` est d'abord jouée à blanc. Si l'extraction échoue, une étape hors réseau est écrite et commitée, jamais improvisée à la main.

## Résultats de la reprise de S1 (10/12/2026)

| Étape | Journal | Heures (UTC) | Code |
|---|---|---|---|
| `reprise` | [`u24-sante-reprise.log`](u24-sante-reprise.log) | 22:28:35Z à 22:28:42Z | 0 (10 cas, 0 écart) |
| `lecture` (passage 2) | [`u24-sante-lecture.log`](u24-sante-lecture.log) | 22:28:57Z à 22:28:58Z | 0 |

Le premier passage de `lecture` est renommé [`u24-sante-lecture-passage1.log`](u24-sante-lecture-passage1.log).

- **Le `.deb` est servi en 200.** Son sha256 (`67404a56…`) et sa taille (7 836 octets) égalent l'index vérifié. Il y a eu 1 requête pour la reprise, et 2 en tout, vers `snapshot.ubuntu.com` seulement, sans redirection.
- **Contenu** (`dpkg-deb -c`, noms lus) : `debian.csv`, `devuan.csv`, `elxr.csv`, `ubuntu.csv` sous `usr/share/distro-info/`, et trois fichiers de documentation.
- **Avant de rejouer `lecture`**, sa branche qui lit le csv du `.deb` a été jouée à blanc (scratchpad, `unshare -rn`, dossier effacé ensuite) :
  - copie identique au csv de l'hôte : SA3 et SA4 tenues ;
  - copie dont une autre ligne est changée : SA3 non tenue, ligne `noble` identique.

| N° | Résultat |
|---|---|
| SA1 | **Tenue** (reprise) : sha256 et taille conformes. |
| SA2 | **Tenue** : 2 requêtes en tout, un seul hôte. |
| SA3 | **Tenue** : le `ubuntu.csv` du `.deb` est identique à celui de l'hôte. |
| SA4 | **Tenue** : la ligne `noble` du csv du `.deb` (en-tête lu dans le fichier) donne `eol` **2029-05-31**, `eol-server` 2029-05-31, `eol-esm` 2034-04-25, `eol-legacy` 2039-04-28 ; `release` le 2024-04-25. La source est l'archive, figée par sha256 à T. |

**Ligne de la table résultat → verdict** : la première (SA1 à SA4 tenues). Pour noble, il faut donc choisir entre « À surveiller », « Sain » et « sans entrée ». La grille du verdict s'écrira à sec, dans un fichier à part, puis sera commitée et relue avant la question. Les questions de nodejs et des outils viendront dans des envois suivants.

## Relectures

- Le conseiller a relu l'orientation avant l'écriture, puis le texte après `92c2e14a`. Il a relu le script après `f576772b` ; les deux retouches qui ont suivi (arrêt sur strophe ambiguë, redirections nommées) ne sont pas relues. Il a relu les résultats après `14c2ad84`, puis l'étape `reprise` après `c7ce2511`. La section « Reprise de S1 proposée » et les issues écrites ensuite (404, redirection) ne sont pas relues.
- Retouches faites ensuite, **non relues** :
  - mesures locales marquées « à la main, à rejouer », et étape `lecture` prévue sous les deux choix ;
  - ligne de nodejs ramenée à ce qui est établi, avec les options restantes ;
  - outils distingués (mmdebstrap, sbuild) ;
  - objet du verdict de nodejs 18 lu (doc 04, ligne 153) ;
  - « sans entrée » ajouté pour noble ;
  - ce qu'achète le relevé ;
  - révision de l'hôte signalée pour la poussée.
