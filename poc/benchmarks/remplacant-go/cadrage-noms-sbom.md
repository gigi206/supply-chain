# Corriger les SBOM deb, rpm et la racine SPDX

Écrit le 2026-12-23T14:44:56Z, **avant le code**. Décision du propriétaire, en réponse à la [revue de l'ADR 0009](revue-adr-0009.md) : **« Corriger d'abord les deux
défauts »**.

## Ce que valaient les chiffres de la revue

La revue annonçait 229 avis (deb) et 735 (rpm) une fois corrigé. **C'était un plancher.** La référence indépendante de ce cadrage
(`banc/grype_reference.sh` : les vrais paquets installés par mmdebstrap et dnf, lus par syft 1.38.0 puis Grype 0.104.1) donne :

| | Référence | closure en vigueur | nom et distribution corrigés | et paquet source |
|---|---|---|---|---|
| deb, 162 paquets | **1 347 avis, 410 failles** | 0 | 229 avis, 181 failles manquent | **1 347, aucun écart** |
| rpm, 222 paquets | **1 765 avis, 634 failles** | 0 | 587 avis, 52 failles manquent | 1 689, aucune faille ne manque |

**Troisième cause, donc** : une faille Debian est classée par paquet **source** (`glibc`), et closure n'écrit que le paquet binaire (`libc6`). 115 paquets deb
sur 162 sont dans ce cas. syft l'écrit dans le PURL (`upstream=glibc`). Les 76 avis rpm restants viennent de la sonde, qui n'a lu le paquet
source que de 220 rpm sur 222 (lecture par expression régulière) ; à confirmer par NS-2.
Détail : [grype-reference-avant.txt](resultats/grype-reference-avant.txt), [grype-variantes-reference.txt](resultats/grype-variantes-reference.txt).

## Ce qui change

1. **Nom** des composants deb et rpm : sans l'espace de noms, dans tous les SBOM, façade comprise (Hermeto l'écrit ainsi). Fait au composant, pas à
   l'entrée : la PURL garde son espace de noms. Les autres types ne changent pas : npm et Maven remontent leurs avis avec leur « / ».
2. **deb, distribution** : `distro=debian-13` au lieu de `distro=trixie`. Le numéro vient du champ `Version` de l'`InRelease`, déjà contrôlé par l'empreinte du
   verrou, jamais d'une table. Debian écrit sa version ponctuelle (13.7) : seul le premier nombre est gardé, comme dans son `os-release`.
   Le champ `Origin` doit être le vendeur du verrou. **Sinon, ou sans `Version`** (sid) : `distro` reste le nom de la suite, et le SBOM le dit
   (`supply-chain:distribution-unknown`), avec une ligne au journal. Mesuré : Grype ne trouve alors rien et ne le signale pas toujours.
3. **deb, paquet source** : `upstream=<source>` ou `<source>@<version>` quand il diffère du paquet, lu dans l'index contrôlé (champ `Source`).
4. **rpm, paquet source** : `upstream=<fichier .src.rpm>`, lu dans l'en-tête du rpm contrôlé. **Dans les SBOM propres de closure seulement.** La façade garde les
   PURL exactes de Hermeto (K5, 222 sur 222).
5. **rpm, distribution** : non écrite. L'en-tête d'un rpm ne la dit pas, et la déduire de `.el9` serait deviner. Celui qui scanne donne `--distro`, comme avec
   Hermeto ; Grype signale lui-même que la distribution manque.
6. **Racine du SPDX** : `lodash (sources)` au lieu de `lodash`. Une dépendance ne peut pas porter ce nom. Le CycloneDX ne change pas : il n'est pas touché et reste comparé à
   l'oracle octet pour octet. La façade n'a pas ce défaut (racine sans nom, comme Hermeto ; mesuré : 4 avis sur 4).
   Mécanisme dans Grype non établi ; formes essayées : [grype-racine-formes.txt](resultats/grype-racine-formes.txt). Un dossier nommé `openssl` donne aujourd'hui 22 fausses
   failles.

**Choix de session, à valider** : le point 4 (façade égale à Hermeto, SBOM propre plus riche), le point 5, et le libellé du point 6.

## Prédictions

| N° | Prédiction |
|---|---|
| NS-1 | deb, CycloneDX et SPDX, sans option : exactement les 1 347 avis de la référence, ni manque ni surplus. |
| NS-2 | rpm, CycloneDX et SPDX propres, avec `--distro rockylinux:9.7` : exactement les 1 765 avis. Sans option : 0, et Grype signale la distribution. |
| NS-3 | Façade rpm : noms et PURL égaux à ceux de Hermeto (222), et mêmes avis que le SBOM de Hermeto, avec `--distro`. |
| NS-4 | lodash en SPDX : ses 4 avis et rien d'autre. Dossier `openssl` : 0. |
| NS-5 | Tests : Ubuntu (`noble-security`) donne `ubuntu-24.04` ; sans `Version` ou avec un autre `Origin`, la lacune est nommée. |
| NS-6 | Rejeu complet : 43 fermetures égales sur 43, et les mêmes bilans que le rejeu 43, aux aléas connus près. |

## Bancs adaptés avant le code

`aretes_deb.py` reconnaît un paquet deb à sa PURL, plus à son nom ; `rejeu_final.sh` compare les PURL rpm propres hors `upstream`, et lance
`grype_reference.sh`, qui garde désormais la correction.

## Verdicts, écrits à partir du 2026-12-23T14:49:45Z

Code `04224648`, 20 paquets de tests verts, binaire **`4d7f35bb…`** (deux compilations identiques). Mesure :
[grype-reference-apres.txt](resultats/grype-reference-apres.txt).

| N° | Verdict | Constat |
|---|---|---|
| NS-1 | **tenue** | deb, CycloneDX et SPDX, sans option : 1 347 avis, 410 failles, aucun écart avec la référence |
| NS-2 | **tenue** | rpm, CycloneDX et SPDX propres, avec `--distro rockylinux:9.7` : 1 765 avis, 634 failles, aucun écart. Sans l'option : 0, et Grype signale la distribution |
| NS-3 | **tenue pour les noms et les PURL, non tenue pour les avis** | noms et PURL égaux à Hermeto (222) ; façade : 582 failles, Hermeto : 710 |
| NS-4 | **tenue** | lodash en SPDX : ses 4 avis ; dossier `openssl` : 0 |
| NS-5 | **tenue** | `TestDistribution`, `TestDebIdentity` |

**Les 76 avis rpm** venaient bien de la sonde : le vrai code n'en laisse aucun.

**Pourquoi NS-3 échoue.** Hermeto écrit la version d'un rpm sans sa « release » (`2.34`), la façade l'écrit en entier (`2.34-231.el9_7.10`). Cet écart existait
avant ce changement ; une recherche dans nos textes n'en trouve aucune mention. **Effet mesuré**
([grype-ecart-hermeto.txt](resultats/grype-ecart-hermeto.txt)) : 127 failles de Hermeto (SBOM du 04/12, version 0.65.1) ne sont pas dans la référence. Les 127 versions installées ont été comparées à la version corrigée donnée par Grype : toutes l'atteignent ou la dépassent.
Exemple : CVE-2023-4911, corrigée en `2.34-60.el9_2.7`, alors que la fermeture porte `2.34-231.el9_7.10`. Ce sont donc de fausses alertes de Hermeto.
La façade n'en a aucune, et toutes ses failles sont aussi chez Hermeto.

**Ce que la façade ne montre pas** : 52 failles rpm sur 634, faute du paquet source dans le PURL. Hermeto en manque 51 : CVE-2025-11083
est ouverte dans `gdb-minimal`, et Hermeto ne la montre que par une fausse alerte sur `binutils`. C'est le prix des PURL égales.

### Rejeu 44

Commit `0479ba52`, de 2026-12-23T14:48:23Z à 2026-12-23T15:59:59Z :
[rejeu-final-44.log](resultats/rejeu-final-44.log). Comparé ligne à ligne au rejeu 43.

- **NS-6 tenue** : 43 fermetures égales sur 43 ; PURL rpm 222 sur 222 ; 251 cas de verrous sans écart ; 68 SPDX et 90 CycloneDX valides ; la mesure Grype redonne les
  mêmes chiffres. `X5 KO pnpm-redirige` est déjà au rejeu 43.
- **Aléas, dans leurs règles écrites** : PW10, 325 roues et 5 refus (la somme fait 330 ; le nombre de refus n'avait pas dépassé 4 ; 5 aussi au rejeu 45) ; yarn seul, 39 connexions au
  port 443 (38 à 53 déjà vues) ; MT-403 comme au rejeu 42 ; textes de progression de pnpm ; ordre des téléchargements de l'oracle et de Hermeto.
- **Rejoués seuls** (2026-12-23T16:01:52Z à 2026-12-23T16:06:03Z) : 32 connexions ; PW10, 327 roues et 3 refus.

## Relecture du 2026-12-23T16:10:27Z

- **Écart à la règle « tests avant le code »** : ils ont été écrits avant, mais commités avec lui (`04224648`), et leur échec constaté était une erreur de compilation.
- **223 paquets rpm chez syft contre 222** : le paquet de plus est `gpg-pubkey`, une clé et non un rpm de la fermeture.
- **Choix de session, à valider par le propriétaire** (faits avant de lui être posés) : PURL de Hermeto gardées dans la façade, qui ne montre donc pas 52 failles ; distribution rpm non
  écrite ; racine `<dossier> (sources)` ; champ `version` des rpm complet dans la façade, à la différence de Hermeto. En changer un coûte un rejeu.

## Effet

**Binaire en vigueur jusqu'au rejeu 45 : `4d7f35bbfeb567336c39bb3c4bfce03ed0188dfe36b1df1b786ad63b76618a2c`**, à la place de
`8b5cb91b…`. Même Go (1.27.3). Copie : `~/.cache/supply-chain-argo-l3/remplacant-go/en-vigueur/closure-4d7f35bb`.

**Limites** :
- **sans `--distro`, un SBOM rpm ne remonte toujours rien** ; Grype le signale ;
- **`trixie-updates` et `trixie-backports` ne remontent rien**, comme sid et tout dépôt d'un autre éditeur ; le SBOM et le journal le nomment. Lu dans les vrais
  `InRelease` (instantané du 05/11) : `trixie-updates` écrit `Version: 13-updates`, que le code refuse ; `trixie-backports` écrit `Origin: Debian Backports`
  sans version. `trixie`, `trixie-security` et `bookworm-security` passent, ainsi que `noble-updates` et `noble-security`. « 410 sur 410 » vaut pour la seule poche
  `trixie`. **Trouvé à la relecture, après le rejeu ; corrigé par l'additif « tous les dépôts »** ;
- Ubuntu n'est tenu que par un test (mesuré depuis : additif « tous les dépôts ») ;
- mesuré avec Grype 0.104.1 seul, sur une fermeture deb et une rpm ;
- l'image d'essai du 23/12 embarque l'ancien binaire.

## Additif du 2026-12-23T16:32:14Z : tous les dépôts

Décision du propriétaire : **« Oui corrige tout »**, en réponse à « Je corrige aussi `trixie-updates` et `trixie-backports` ? ». Écrit avant le code ; les tests sont commités
avec ce texte et échouent sur le code en vigueur.

### Le défaut est plus grand qu'annoncé

La mesure sur les vrais dépôts ([grype-poches-avant.txt](resultats/grype-poches-avant.txt)) montre que closure **refuse** tout paquet de `trixie-security`, `trixie-updates`,
`trixie-proposed-updates` et `trixie-backports` : leur `InRelease` liste `Packages.xz` sans `Packages.gz`, et closure exigeait les deux. La phrase « `trixie-security` et
`bookworm-security` passent », plus haut, ne valait que pour le numéro de version. closure n'a donc jamais pu prendre un correctif de sécurité de Debian. Le refus est
net (code 2), rien ne passe en silence.

Dans la même mesure, Ubuntu (`noble`, `-updates`, `-security`) est exact : 231 avis sur 231.

### Règles

1. **Index** : `Packages.gz` ou `Packages.xz`, au moins un, chacun contrôlé et gardé s'il est listé. Le `.gz` est lu quand il existe, sinon le `.xz`, par le décodeur déjà présent.
2. **`13-updates`** : le numéro est 13. Aucun autre suffixe n'est admis.
3. **Backports** (`Origin: Debian Backports`, `Codename: trixie-backports`) : la distribution du dépôt du **même verrou** dont le `Codename` est `trixie`. Sans lui, inconnue et nommée.
4. **sid** : `debian-unstable`, d'après `Suite: unstable`. syft n'écrit que `debian`, et Grype prend alors les avis de sept versions de Debian (49 au lieu de 31).
5. **testing** : `debian-<Codename>`, par exemple `debian-forky`. `forky-updates` reste inconnue et nommée.

### Prédictions

| N° | Prédiction (`banc/grype_poches.py`) |
|---|---|
| TD-1 | Cinq dépôts Debian ensemble : code 0, aucun refus, `debian-13` partout, mêmes avis que la référence ; des avis dans d'autres dépôts que `trixie`. |
| TD-2 | Le vrai `apt`, hors réseau, lit les cinq dépôts sans erreur et en tire chaque paquet. |
| TD-3 | `trixie-backports` seul : fermé, distribution inconnue, nommée au SBOM et au journal. |
| TD-4 | sid et testing : mêmes avis que la référence avec `--distro debian:unstable` et `debian:14`. |
| TD-5 | Ubuntu : toujours 231 sur 231. |
| TD-6 | Verrou `trixie` du rejeu : sortie octet pour octet égale à celle de `4d7f35bb`. Rejeu 45 égal au 44, aux aléas connus près. |

**Ajout du 2026-12-23T16:34:09Z, après une première mesure (code `469f1005`)** : la fermeture des cinq dépôts passe, mais `closure env` la refuse. L'`InRelease` de
`trixie-security` écrit ses composants `updates/main`, alors que ses fichiers sont sous `main/` ; apt retire ce préfixe, `env` ne le faisait pas. À la lecture, `env`
donne aussi le trousseau de Debian aux dépôts Ubuntu. Règles : 6. le composant est la dernière partie du nom ; 7. trousseau selon `Origin` (`Ubuntu` : `ubuntu-archive-keyring`).
**TD-7** : le vrai `apt`, hors réseau, lit aussi les trois dépôts Ubuntu et en tire chaque paquet (apt de l'hôte, sans droits).

Les quatre choix de session de la « Relecture » sont gardés : annoncés au propriétaire, il n'en a contesté aucun.

### Mesures avant le rejeu (binaire `c32c414306250cdb99ff66871fcd7ef0f7a8ef1371a03d9ee6a9e2a9d5a97d92`)

[grype-poches-apres.txt](resultats/grype-poches-apres.txt). Un premier passage de TD-7 échouait par le banc : `/etc/apt/apt.conf.d/50appstream` de l'hôte demande des icônes
que la fermeture n'a pas. Le banc s'en isole ; **sur un poste de bureau, `apt` avec la configuration de closure échouerait de même**, pas dans un conteneur.

| N° | Verdict | Constat |
|---|---|---|
| TD-1 | **tenue** | 269 avis sur 269 : 112 de `trixie`, 42 de `-security`, 1 de `-proposed-updates`, 114 de `-backports` ; 0 pour `tzdata`, seul paquet pris dans `-updates`, comme la référence |
| TD-2 | **tenue** | `update` sans erreur, 21 paquets tirés sur 21 |
| TD-3 | **tenue** | distribution inconnue, nommée au SBOM et au journal ; 78 avis manquent donc |
| TD-4 | **tenue** | sid : 31 sur 31 ; testing : 8 sur 8 |
| TD-5 | **tenue** | 231 sur 231 |
| TD-7 | **tenue** | `update` sans erreur, 12 paquets tirés sur 12 |

**Debian 12**, ajouté au banc ensuite (2026-12-23T16:43:51Z, sans prédiction) : `bookworm`, `-security`, `-updates` et `-backports`, 187 avis sur 187.

**Avis écartés pour sid et testing** (`banc/grype_sid_ecartes.py`) : les 18 et 28 avis que syft seul ferait remonter viennent tous d'avis écrits pour Debian 7, 8, 10 ou 11.

**Choix de session, à valider** : pour sid et testing, l'égalité est mesurée avec un `--distro` donné à la référence, pas avec syft seul (49 et 36 avis). `debian-forky` suppose que
le scanner connaît ce nom ; Grype 0.104.1 le connaît.

**Périmètre** : la question au propriétaire portait sur deux dépôts. La règle des index, le composant de `-security`, le trousseau d'Ubuntu, sid et testing s'y ajoutent : sans
les deux premiers, aucun de ces dépôts ne se ferme ni ne s'installe.

TD-6, octets : verrou `trixie`, fermeture et `env` égaux à ceux de `4d7f35bb`.

### Rejeu 45

Commit `226bde6c`, binaire `c32c4143…`, de 2026-12-23T16:52:14Z à 2026-12-23T17:53:39Z, code 0 : [rejeu-final-45.log](resultats/rejeu-final-45.log). Comparé ligne à ligne au rejeu 44.

- 43 fermetures égales sur 43 ; 251 et 13 980 cas de verrous sans écart ; PURL rpm 222 sur 222 ; 68 SPDX et 90 CycloneDX valides ; mesure Grype du 44 inchangée ;
  le nouveau banc des dépôts redonne ses chiffres.
- **Aléas dans leurs plages** : yarn seul (36 connexions), `pnpm-altere` (509 demandes), MT-403 du client (7 refus et 7 sdists font 14), oracle et Hermeto selon l'ordre.
- **Hors plage** : MT-403 pnpm, 6 demandes après le 403 ; 0 à 4 dans les rejeux 35 à 44. **Critère, écrit le 2026-12-23T17:55:47Z avant la répétition** (12 passages par binaire,
  `4d7f35bb` et `c32c4143` en alternance) : c'est un aléa si le code est 5 et `bom.json` absent à chaque passage, et si les plages des deux binaires se recouvrent.
- **Mesuré** ([pnpm-repetition-45.txt](resultats/pnpm-repetition-45.txt)) : **critère tenu, c'est un aléa.** Code 5 et aucun `bom.json` sur les 24 passages ; demandes après le 403 :
  0 à 12 avec `4d7f35bb`, 0 à 25 avec `c32c4143`, dix passages sur douze à 2 au plus pour chacun. La plage connue était trop étroite.

**TD-6 tenue.** Les sept prédictions de l'additif le sont.

**Binaire en vigueur depuis le 2026-12-23T18:03:44Z : `c32c414306250cdb99ff66871fcd7ef0f7a8ef1371a03d9ee6a9e2a9d5a97d92`**, à la place de `4d7f35bb…` (même
compilation). Copie : `~/.cache/supply-chain-argo-l3/remplacant-go/en-vigueur/closure-c32c4143`.

### Relecture du 2026-12-23T18:07:38Z

- **Arêtes deb** : le banc réécrit compare bien 162 ensembles, tous égaux à ceux d'apt, et son témoin négatif réagit.
- **SBOM des six cas de dépôts**, dont celui à lacune nommée : 6 SPDX et 6 CycloneDX valides.
- **Grype ne signale pas toujours la distribution manquante d'un rpm** : avec `-q`, comme le lance le scan de la plateforme (`07a-sbom-grype/politique/scanner.sh`), rien ne s'affiche, code 0,
  0 avis. Le résultat JSON porte alors une distribution vide. Refuser un tel scan est la décision **D14**, déjà ouverte. closure ne nomme pas cette lacune dans son SBOM rpm, alors qu'il le
  fait pour deb.
- **Limites** : `trixie-backports` avec `trixie-security` mais sans `trixie` reste de distribution inconnue ; `closure env` refuse un dépôt dont les fichiers seraient vraiment sous
  `updates/main/` ; `apt` n'est pas mesuré sur Debian 12.

## Validation du propriétaire (2026-12-23T18:22:01Z)

**« Valide »**, en réponse à « Validez-vous mes cinq choix sur les SBOM ? » : PURL de Hermeto dans la façade (582 failles rpm sur 634) ; distribution rpm non écrite ; racine SPDX
`<dossier> (sources)` ; version rpm complète dans la façade ; sid et testing limités aux avis de leur version. Les mentions « à valider » plus haut sont closes. Le binaire `c32c4143…` est en
vigueur sans réserve. **D14** (refuser un scan sans distribution) reste ouverte, du côté du scan. Chapitre clos.

**Rectifié le 2026-12-23T18:40:58Z** : D14 n'est pas « ouverte ». Sur la branche principale, le propriétaire l'a **reportée** le 2026-12-01 au premier scan de rpm dans la plateforme (« Reporter au scan rpm »,
docs/03 et README de la 07a) ; elle y est une réserve nommée. Cette branche-ci n'a pas ce texte.
