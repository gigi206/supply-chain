# Essai d'image de prefetch pour closure (A1, B1, C1)

Écrit le 2026-12-23T08:10:13Z, **avant toute mesure**. Accord du propriétaire : « 1 » (lancer l'essai, téléchargement de node 22.22.2 et de ses
dépendances dans le magasin Nix compris), en réponse à [bilan-image-prefetch.md](bilan-image-prefetch.md), section 7.

L'essai ne tranche pas Q7. Il reste sur l'hôte : ni cluster, ni Zot, ni liste revue, ni signature. L'outil n'est pas modifié,
et le binaire en vigueur reste `e282a404…` (Go 1.24.7).

## Ce qui est construit

- **Image** : [banc/image-prefetch/Dockerfile](banc/image-prefetch/Dockerfile), même forme que l'image en service (aucune base, aucun
  réseau pendant la construction, uid 65532, `HOME=/tmp`).
- **Contenu** : closure, Go 1.27.3, node 22 avec son npm, git, python3 (contrôle du verrou npm de la tâche), autorités, busybox.
- **Go 1.27.3 et non 1.26.10** : c'est le go que closure lance déjà sur l'hôte. La comparaison ne porte ainsi que sur l'image.
- **Un seul binaire closure** : le même fichier passe le rejeu et entre dans l'image.
- **Script** : [banc/image_prefetch.sh](banc/image_prefetch.sh). `rejeu_final.sh` reçoit la variable `GO_OUTIL` ; sans elle, il compile toujours
  par Go 1.24.7. sample-app y reste construite en 1.24.7.

## Constats de lecture, avant mesure

- Téléchargement simulé : 10 chemins, 34,4 Mio (139,4 Mio dépliés).
- closure donne à git un environnement vidé, **sans `SSL_CERT_FILE`** (git.go:103). Dans l'image, git doit donc trouver seul les autorités.
- sample-app n'a pas de dépendance git, et le contrôle du verrou de la tâche en service les refuse. Le projet `npm-chalk` du banc est
  ajouté pour exercer `CLOSURE_GIT`, hors du chemin de service.

## Prédictions

Les quatre premières viennent du bilan ; IP-5 à IP-8 sont ajoutées ici.

| N° | Prédiction |
|---|---|
| IP-1 | Le npm livré avec node 22.22.2 est un npm 10. |
| IP-2 | closure compilé par Go 1.27.3 est identique sur deux compilations et passe le rejeu complet : mêmes bilans que le rejeu 41, aux aléas connus près. |
| IP-3 | L'image a le même digest sur deux constructions sans cache. |
| IP-4 | Pour sample-app, la fermeture faite dans l'image (racine en lecture seule, sans privilège) est identique, fichier par fichier, à celle de l'hôte, SBOM et `closure.json` compris, à `SOURCE_DATE_EPOCH=0`. |
| IP-5 | Même égalité pour `npm-chalk`, dont les dépendances git passent par le git de l'image. Moins sûre : autorités trouvées sans variable, et archives git produites par deux versions de git. |
| IP-6 | Témoin : un octet ajouté à un fichier fait échouer la comparaison. |
| IP-7 | Témoins de refus : sans réseau, sans `CLOSURE_GIT` (npm-chalk) et sans node, closure sort en erreur ; les deux derniers nomment le binaire manquant. |
| IP-8 | Le contrôle du verrou de la tâche en service, extrait tel quel, admet sample-app et refuse `npm-chalk`. |

**Ajoutée après IP-4 à IP-8, avant sa mesure** : IP-9, la façade (`closure hermeto fetch-deps`, la ligne de commande de la tâche en
service) réussit dans l'image pour sample-app et y donne les mêmes fichiers que sur l'hôte.

Un passage de plus sur l'hôte, avec le node et le git de Nix, sépare en cas d'écart l'effet des versions de celui de l'image.

**Aléas connus du rejeu** : PW4b, PW10, témoins pnpm, MT-403 du porteur pip, connexions 443 de yarn, doublons generic de l'oracle,
`fichier-dossier` côté Hermeto. Un aléa qui tombe est rejoué seul avant de conclure.

**Limite connue** : `go.mod` garde `go 1.24` ; les réglages `GODEBUG` retenus par Go 1.27.3 sont relevés dans le binaire.

## Résultats

Journaux : `resultats/image-prefetch-*.txt`. Heures relevées par le script.

| N° | Issue | Mesure |
|---|---|---|
| IP-1 | **tenue** | npm 10.9.7 avec node 22.22.2, admis par closure. |
| IP-2 | **tenue, deux bancs rejoués** | Deux compilations identiques : `b338360d4fd83ee0…`. Rejeu 42 complet avec ce binaire (08:10:28Z à 09:13:21Z) : mêmes bilans que le rejeu 41, écarts restants expliqués. Deux bancs faussés par un disque plein, rejoués seuls et égaux (voir plus bas). |
| IP-3 | **tenue** | `sha256:e407e5859fc5d4a821245372e708dfd08d815d636786091399f0aa9970143d37` deux fois ; archive de 221 Mo (198 pour l'image en service). |
| IP-4 | **tenue au passage 2** | 7 fichiers identiques, SBOM et `closure.json` compris, entre l'image, l'hôte, et l'hôte avec node et git de Nix. |
| IP-5 | **tenue au passage 2** | 14 fichiers identiques pour `npm-chalk`. git trouve les autorités sans variable, et git 2.51.2 donne les mêmes archives que celui de l'hôte. |
| IP-6 | **tenue** | Un octet ajouté : la comparaison nomme le fichier changé. |
| IP-7 | **tenue** | Code 2 dans les trois cas : `EAI_AGAIN` sans réseau, `git missing: /usr/bin/git`, `node not found in PATH`. |
| IP-8 | **tenue** | sample-app admis, `npm-chalk` refusé (code 1). |
| IP-9 | **en partie fausse** | La façade réussit dans l'image (code 0). 8 fichiers sur 9 sont identiques ; `.build-config.json` diffère par le seul chemin absolu des sources (`abspath`), et devient identique une fois ce chemin neutralisé. Ma prédiction oubliait ce champ. |

**Passage 1 de IP-4 et IP-5 : écart, dû au banc.** Les deux SBOM différaient, même entre les deux passages sur l'hôte ; `deps/` et
`closure.json` étaient identiques. closure donne au composant racine le nom du dossier des sources, et le banc nommait ces dossiers
différemment. Au passage 2, ils s'appellent tous `depot`, comme dans la tâche.

**Rejeu 42, lecture de IP-2** (`banc/rejeux_compare.sh`, dates, dossiers et empreinte neutralisés) :
- **Disque plein pendant le rejeu.** Il a écrit 60 Go, l'image 10, pour 75 Go libres au départ, non contrôlés avant le lancement. Deux
  bancs portent l'erreur « no space left » : `yarn_projet` (YF0 refusé) et `generic_etendu` (deux cas illisibles).
- **Reprise de ces deux bancs seuls** (09:14:45Z à 09:15:23Z, même binaire) : toutes leurs lignes sont dans le rejeu 41, sauf celle qui
  affiche l'empreinte du binaire.
- **Aléas** : PW4b et PW10 au même résultat que les rejeux 36, 37 et 40.
- **MT-403 (porteur pip) : 0 refus « après le 403 »**, valeur jamais vue aux rejeux 39 à 41. Cas rejoué seul 12 fois par binaire
  (`banc/mt403_client_repete.sh`) : elle sort 2 fois sur 12 avec `b338360d` (Go 1.27.3) et 2 fois sur 12 avec `e282a404` (Go 1.24.7). C'est une
  course entre téléchargements, pas un effet du binaire ni du disque.
- **Compte de connexions 1104 au lieu de 1200** : le banc `yarn_registre.sh` lance yarn seul, sans closure ; la valeur figure aussi aux rejeux
  35 et 36.
- **Autres différences** : commits et chemins propres au banc, version de mise de l'hôte (2026.12.10 puis 2026.12.14).
- **Limite** : le relevé des annotations (`c2_annotations.sh`) a tourné avant la reprise ; il n'a pas vu le SBOM de YF0 rejoué.
- `X5 KO pnpm-redirige` figure à l'identique au rejeu 41.
- `rejeu_final.sh` refuse maintenant de partir sous 80 Go libres.

### Constats

1. **Nom du composant racine.** Dans la tâche en service, les sources sont toujours clonées dans `/tmp/depot`. Avec `closure fetch`, le SBOM de
   chaque projet aurait donc `depot` pour racine. À régler dans la tâche (nom du dossier) si closure y entre.
2. **Réglages TLS anciens malgré Go 1.27.3.** `go.mod` reste à `go 1.24` ; le binaire porte `tlssha1=1` et `tlssecpmlkem=0` (relevé
   `go version -m`). `tlssha1=1` est la valeur d'avant Go 1.25 (`internal/godebugs/table.go`) et admet encore SHA-1 dans la
   négociation. Ce n'est pas un recul face au binaire en vigueur (Go 1.24.7, d'avant ce changement). Mais changer de compilateur ne suffit
   pas : il faut aussi relever la ligne `go`, ce qui demande un nouveau rejeu.
3. **`prefetch.sh image` (brique 03) devrait échouer sur l'hôte actuel** (déduit, non lancé). Sa ligne 87 emploie `cp -a --parents` avec
   un chemin absolu. Le `cp` d'uutils 0.12.0, posé par la mise à jour du 15 décembre, prend alors la source pour destination et
   s'arrête (reproduit à part). Le banc passe par un chemin relatif. La brique 03 n'est pas modifiée.
4. **Aucun `/usr/bin` dans l'image** : sans conséquence pour gomod et npm, `CLOSURE_GIT` étant posé.

### Ce que l'essai ne couvre pas

- Le cluster : pas de pod, pas de Kata, pas de politique réseau, pas d'autorité privée montée.
- Les autres types : ni leurs binaires ni leurs portes ne sont dans l'image.
- La santé des versions : le dernier correctif de Go, node et git reste à choisir au moment de signer.

## Bilan

L'essai A1, B1 et C1 est concluant **sur l'hôte**. L'image se construit à l'identique, et closure y donne les mêmes fermetures que hors de
l'image, pour gomod et npm. Q7 reste ouverte et l'ADR 0009 reste Proposé. Le binaire en vigueur ne change pas (`e282a404…`) :
`b338360d…` est prêt et rejoué, à adopter sur décision, de préférence avec la ligne `go` relevée.

# Image au verrou Nix propre et à jour (2026-12-23T21:55:31Z, avant toute construction)

Demande du propriétaire : « Préparer l'image (Reco.) ». Méthode tranchée par Q7 (A1, B1 avec un verrou à jour et propre à l'image, C1). Toujours sur l'hôte : ni cluster, ni Zot, ni
liste revue, ni signature. closure n'est pas modifié.

## Lu avant de construire

- **Verrou** : [banc/image-prefetch/flake.nix](banc/image-prefetch/flake.nix) et `flake.lock`, archive immuable `nixos-26.11.3221.1fbe61b5b277`, celle que sert le canal `nixos-26.11` à 21:50:29Z.
  `poc/benchmarks/nix` n'est pas touché.
- **Versions** : node 22.24.0 (dernière version 22 de nodejs.org, publiée le 2026-12-07, de sécurité), npm 10.9.9, git 2.56.1, python 3.13.18, autorités 3.131.1, busybox 1.37.0.
  54 chemins, 115,7 Mio téléchargés, 427,8 Mio dépliés.
- **node est découpé** dans ce nixpkgs : `bin/node` est un lien vers `nodejs-slim`, qui n'a pas de npm. closure cherche npm à côté du node **résolu** : il refuserait. La variable
  `CLOSURE_NPM_CLI`, déjà lue par closure, donne le chemin ; l'image la pose. Aucun code ne change, donc pas de rejeu.
- **Go** : l'image embarque 1.27.5, qui a aussi compilé closure. Le rejeu 46 a fait exécuter 1.27.3 par closure ; un passage de plus sur l'hôte sépare cet effet. closure n'a pas de porte de version pour go.
- **busybox** vient du même verrou ; l'essai précédent prenait celle de l'ancien nixpkgs.

## Prédictions

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| IV-1 | closure compilé deux fois par le script : `a1f65bbb…`, le binaire en vigueur | une autre empreinte |
| IV-2 | Clôture Nix : copies égales à leur narHash, contenus et signatures vérifiés par `nix store verify`, les cinq entrées comprises | un écart |
| IV-3 | Même digest d'image sur deux constructions sans cache, différent de `8093a8a4…` | deux digests |
| IV-4 | sample-app : mêmes fichiers dans l'image et sur l'hôte, et même arbre que l'essai précédent (`1ba80855febed743`) | un fichier d'écart |
| IV-5 | npm-chalk (dépendances git) : idem, arbre `bd56a6d1f326a417` | un fichier d'écart |
| IV-6 | sample-app sur l'hôte : même arbre avec go 1.27.3 et go 1.27.5 | un fichier d'écart |
| IV-7 | Refus nommés, code 2 : sans réseau, sans `CLOSURE_GIT`, sans node, et sans `CLOSURE_NPM_CLI` (npm-cli.js introuvable) | un code 0, ou un refus muet |
| IV-8 | Contrôle du verrou de la tâche en service : admet sample-app, refuse npm-chalk | l'inverse |
| IV-9 | Façade : mêmes fichiers dans l'image et sur l'hôte, une fois neutralisé le chemin des sources dans `.build-config.json` | un autre écart |

**Relevé sans prédiction** : failles vues par Grype dans l'ancienne et la nouvelle image, avec la base locale.

**Réserve connue d'avance** : le npm 10.9.9 et le go 1.27.5 de l'image ne sont couverts que par ces deux projets. Les bancs du rejeu tournent avec npm 10.9.4 et go 1.27.3.

## Verdicts (2026-12-23T22:02:07Z)

Journal : [image-prefetch-a1f65bbb.txt](resultats/image-prefetch-a1f65bbb.txt), de 21:55:38Z à 22:01:41Z. La façade y figure deux fois : le premier passage a été coupé par la limite de temps de la commande de
session, le second est complet.

| N° | Issue | Mesure |
|---|---|---|
| IV-1 | **tenue** | `a1f65bbb…` deux fois ; Go 1.27.5 égal à sum.golang.org. |
| IV-2 | **tenue** | 56 chemins copiés, 0 écart de narHash ; contenus et signatures vérifiés pour les cinq entrées et leur clôture. |
| IV-3 | **tenue** | `sha256:92150d0717177a7e9f2eec6c017b588842b579777d49c94b65f0442fd4d7df40` deux fois ; archive de 234 Mo (221 avant). |
| IV-4 | **tenue** | 7 fichiers, arbre `1ba80855febed743` : image, hôte, hôte avec node et git de Nix, essai précédent. |
| IV-5 | **tenue** | 14 fichiers, arbre `bd56a6d1f326a417`, idem. |
| IV-6 | **tenue** | Même arbre avec go 1.27.3 et go 1.27.5. |
| IV-7 | **tenue** | Code 2 dans les quatre cas. Sans `CLOSURE_NPM_CLI`, closure nomme le fichier absent de `nodejs-slim` : la variable est donc nécessaire. |
| IV-8 | **tenue** | sample-app admis, npm-chalk refusé (code 1). |
| IV-9 | **tenue** | 9 fichiers égaux, chemin des sources neutralisé dans `.build-config.json` (une ligne). |

Témoin de la comparaison : un octet ajouté est vu, et le fichier nommé. Son libellé, « IV-6 témoin » par erreur, a été corrigé après le commit des prédictions et avant la mesure ; rien d'autre n'a changé dans le banc.

**Relevé Grype** ([image-prefetch-grype.txt](resultats/image-prefetch-grype.txt), base du 30/11/2026, donc sans les avis de décembre) : 241 avis avec l'ancien verrou, **62** avec le nouveau ; de 12 à 2 critiques.
Les 62 ne sont pas triés un par un *(triés depuis, et ce relevé ne voyait pas les paquets de npm : [cadrage-tri-avis.md](cadrage-tri-avis.md), 2026-12-23T23:09:55Z)*. Lu :
- **libssh2** (10, dont un critique) : nixpkgs applique un correctif pour chacune des dix failles ; Grype ne lit que la version. Correctifs lus par leur nom, non relus.
- **Modules de Go** (l'autre critique compris) : relevés dans les fichiers `go.mod` des sources de Go 1.27.5, dernière version de Go ; atteignabilité non mesurée.
- **openssl 3.5.9** (12, dont 9 élevés) : tous corrigés en 3.5.10 selon Grype *(faux pour CVE-2026-95690 : 3.5.11 selon OpenSSL, voir le relevé en fin de fichier)*. node, git et python en dépendent, et le pod aura le réseau. Le verrou est déjà la tête du canal `nixos-26.11` : il faut **attendre que le canal
  la publie**, puis monter le verrou, avant une signature.
- **sqlite** (1, élevé), python (8), busybox (3), ada (1) : aucun critique ; non étudiés.

**Bilan** : l'image à jour est prête **sur l'hôte**, pour gomod et npm. Elle n'est ni publiée, ni signée, ni essayée dans un pod. Hermeto 0.64.0 reste en service. *(Depuis : publiée dans Zot, 2026-12-23T22:34:49Z, et essayée dans un pod, 22:44:06Z : [cadrage-pod-closure.md](cadrage-pod-closure.md).)*

## Relevé openssl (2026-12-23T22:56:16Z)

Lu en ligne de 22:52:35Z à 22:55:36Z, sans rien installer ni toucher au cluster. Sources : `default.nix` d'openssl sur les branches de nixpkgs, page des failles d'OpenSSL 3.5, tags du dépôt openssl, API du NVD et de CVE.

- **3.5.10 n'est pas dans le canal** : `nixos-26.11`, `nixos-26.11-small`, `release-26.11` et `staging-next-26.11` ont 3.5.9. Seule `staging-26.11` a 3.5.10 (nixpkgs 596175, fusionnée le 2026-12-01T21:57:44Z).
  La tête du canal est toujours celle du verrou (`1fbe61b5…`). Aucune demande de fusion ouverte de `staging-next-26.11` vers `release-26.11` : **pas de date**.
- **3.5.10 ne suffit plus** : OpenSSL compte 15 failles ouvertes en 3.5.9, dont 13 corrigées en 3.5.10 et 2 en 3.5.11 (CVE-2026-120664 et CVE-2026-95690, publiées le 22/12). Le tag `openssl-3.5.11` n'existe pas.
- **Écart avec Grype** : sa base du 30/11 en donne 12, et dit CVE-2026-95690 corrigée en 3.5.10. OpenSSL dit 3.5.11. Manquent dans cette base : CVE-2026-120664, CVE-2026-120666, CVE-2026-84785.
- **Gravité** : OpenSSL classe les 15 « Low ». Grype en classe 9 « High ». Sur trois avis sondés au NVD, le seul score vient de CISA-ADP, et l'analyse du NVD est en attente. Les autres n'ont pas été sondés.
- **Non trié** : l'atteinte de ces failles par closure, node, git ou python n'a pas été étudiée. D'après leurs titres, cinq visent QUIC, une DTLS, et les autres des usages particuliers (AES-SIV, AES-GCM-SIV, CMS, DANE,
  listes de révocation, RFC 3779, lecture de PEM, option Suite B). Un titre ne prouve pas qu'une faille est hors d'atteinte.
- **Repli sur `nixos-26.05`** : il a 3.5.10 et node 22.24.0, mais git 2.54.0, et sa fin de vie est le 2026-12-31. Écarté.
- **Surcharger openssl dans notre verrou** : node, git et python en dépendent et seraient à compiler ici, au lieu d'être pris signés dans le cache de nixpkgs (IV-2). Non essayé.

La condition « attendre 3.5.10 » était un choix de session, et sa cible a bougé. Ce qui conditionne la signature est à trancher par le propriétaire : une version d'openssl, ou un tri des avis avec une base du jour.

# Image avec `da50a7cc…` (2026-12-27T12:23:19Z, avant toute construction)

Accord du propriétaire : « 1 » (préparer la nouvelle image à sec sur l'hôte). Ni cluster, ni Zot, ni liste revue, ni signature. L'image publiée, `sha256:92150d07…` avec `a1f65bbb…`, n'est pas touchée : le banc écrit dans un dossier neuf,
`image-prefetch-da50a7cc`.

## Verrou Nix gardé, lu le 2026-12-27T12:22:22Z

- La tête du canal `nixos-26.11` est `a70507a5bf7d` ; le verrou reste à `1fbe61b5b277`. **openssl y est toujours 3.5.9.** 3.5.10 n'est que dans `staging-next-26.11` et `staging-26.11` ; le tag 3.5.11 n'existe pas.
- Recettes de node 22, python, cacert, sqlite, curl, zlib, glibc, expat, nghttp2, pcre2 et openssl : identiques entre les deux. Celles de git, busybox, libssh2 et libxcrypt n'ont pas été trouvées à l'adresse essayée, donc pas comparées.
- Go 1.27.5 et node 22.24.0 sont toujours les dernières versions de leur série.
- Garder le verrou fait de closure le **seul** changement : le tri des 168 avis ([cadrage-tri-avis.md](cadrage-tri-avis.md)), validé par le propriétaire, porte sur le même contenu. Sa base Grype date du 23/12 ; aucun avis plus récent n'est cherché ici.

## Prédictions

| N° | Prédiction | Ce qui la démentirait |
|---|---|---|
| ID-1 | closure compilé deux fois : `da50a7cc…` | une autre empreinte |
| ID-2 | Même clôture Nix que l'image publiée, chemin pour chemin ; 0 écart de narHash ; signatures vérifiées | un chemin d'écart |
| ID-3 | Même digest d'image sur deux constructions, différent de `92150d07…` | deux digests, ou l'ancien |
| ID-4 | Face à l'image publiée, une seule couche change, celle de `/usr/local/bin/closure` ; la configuration ne change que par cette couche | une autre couche, ou une variable |
| ID-5 | sample-app et npm-chalk : image et hôte égaux, et mêmes arbres qu'avec `a1f65bbb…` (`1ba80855febed743` et `bd56a6d1f326a417`) | un fichier d'écart |
| ID-6 | Refus nommés, code 2 : sans réseau, sans `CLOSURE_GIT`, sans node, sans `CLOSURE_NPM_CLI` | un code 0, ou un refus muet |
| ID-7 | Contrôle du verrou de la tâche en service : admet sample-app, refuse npm-chalk | l'inverse |
| ID-8 | Façade : mêmes fichiers dans l'image et sur l'hôte, chemin des sources neutralisé | un autre écart |
| ID-9 | `fermetures_essai.sh` : la sortie saine garde ses trois empreintes ; avec un `go.sum` modifié, code 2 et **2** refus au lieu de 1 (le projet, et chi, son seul module) | un autre compte, ou une empreinte changée |

ID-9 compte pour la suite : `publier_fermeture.sh` et le banc du pod attendent 1 refus.

## Verdicts (2026-12-27T12:27:52Z)

Journal : [image-prefetch-da50a7cc.txt](resultats/image-prefetch-da50a7cc.txt), de 2026-12-27T12:23:20Z à 12:26:42Z, puis l'essai de refus. VM éteintes.

| N° | Issue | Mesure |
|---|---|---|
| ID-1 | **tenue** | `da50a7cc…` deux fois ; Go 1.27.5 égal à sum.golang.org. |
| ID-2 | **tenue** | 56 chemins, les mêmes que dans l'image publiée ; 0 écart de narHash ; contenus et signatures vérifiés. |
| ID-3 | **tenue** | `sha256:6f9359b159527b146504c7c85b33801ec0532607f332eb0979e1a1ce426eb265` deux fois ; 234 Mo. |
| ID-4 | **tenue** | 5 couches sur 6 identiques à l'image publiée ; seule la dernière, celle de closure, change. Dans la configuration, seule l'empreinte de cette couche change. |
| ID-5 | **tenue** | sample-app 7 fichiers (`1ba80855febed743`), npm-chalk 14 (`bd56a6d1f326a417`) : image, hôte et essais précédents égaux. |
| ID-6 | **tenue** | Code 2 et cause nommée dans les quatre cas. |
| ID-7 | **tenue** | sample-app admis, npm-chalk refusé (code 1). |
| ID-8 | **tenue** | 9 fichiers égaux. |
| ID-9 | **tenue** | Sortie saine : trois empreintes inchangées. `go.sum` modifié : code 2, 2 refus (sample-app et chi), 1 avec `a1f65bbb…` rejoué à côté. |

Témoin de la comparaison : l'octet ajouté est vu (KO attendu).

**Bilan** : la nouvelle image est prête **sur l'hôte**. Elle n'est ni publiée, ni signée, ni essayée dans un pod ; l'image publiée et les tâches signées portent toujours `a1f65bbb…`.

**Ce que la suite touchera**, chaque écriture sous accord nommé :

- publication dans Zot, puis pod d'essai (VM allumées, OpenBao à desceller) ;
- à signer de nouveau : `prefetch-gomod`, qui cite l'image, et la pipeline `prefetch-sources-sample-app`, qui cite le bundle de cette tâche ;
- `publier-fermeture` ne cite pas cette image : sa signature reste bonne. Sa garde exige une liste de refus vide, donc le nombre de refus n'y change rien ;
- digests à changer dans `pod_closure.sh`, `signature_tache.sh`, `tekton_cluster.sh`, `tri_avis.sh` et `suite_closure.sh` ; `fermetures_essai.sh` accepte déjà `CLOSURE_ESSAI=da50a7cc REFUS_ESSAI=2`.

**Réserves** : openssl 3.5.9 est toujours là, comme dans l'image publiée. Aucun avis paru depuis la base Grype du 23/12 n'a été cherché.
