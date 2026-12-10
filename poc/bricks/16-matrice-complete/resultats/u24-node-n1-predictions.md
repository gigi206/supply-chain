# Brique 16, Ubuntu 24.04 : N1, relevé de Node.js amont (plan et prédictions, à sec)

Écrit le 10/12/2026, à partir de 23:18:34Z (`date -u`), sur « continue », après le [cadrage de Node amont](u24-node-cadrage.md) (`c70bbb3a`). **Préparation à sec** : aucune requête, ni `kubectl`, ni VM, ni Zot. Le relevé demande un **accord nommé** (hôtes et requêtes listés ci-dessous). Le script sera écrit après l'accord, commité, relu, puis lancé.

## Pourquoi, et avant quoi

N2 pose deux choses au propriétaire : le verdict de Node.js amont au doc 04, et le choix de la ligne de Node. Le critère de choix est déjà écrit ([cadrage](u24-node-cadrage.md), section « Critère de choix de la ligne ») : une ligne **LTS** (Active ou Maintenance), avec au moins une release dans les 6 derniers mois, dont l'archive linux-x64 a un fichier de sommes **signé** ; s'il en reste plusieurs, la fin de vie déclarée **la plus lointaine**. N1 relève ce qu'il faut pour appliquer ce critère et remplir la grille du §1 du doc 04. **Aucune archive n'est téléchargée** en N1 (c'est N3).

## Lectures locales faites (sans réseau)

| Lecture | Valeur | Source |
|---|---|---|
| Node.js amont au doc 04 | **aucune entrée** (seulement nodejs 18 de Debian, ligne 153, et nodejs de noble, ligne 155) | [cadrage](u24-node-cadrage.md), ligne 19 |
| dernières 18.x et 20.x | v18.20.8 du 2025-03-27, v20.20.2 du 2026-03-24, lues le 07/12 dans `index.json` (non signé) | [`d12-sante-lecture.log`](d12-sante-lecture.log), lignes 88 et 89 ; le fichier lui-même n'est plus en cache (`16/sante/` effacé le 07/12) |
| autres lignes (22 et au-delà), dates de fin de vie | **non lues** : rien d'archivé | — |
| précédent de forme | Go amont : santé par [`sante-go-amont.sh`](../../07d-deb-go126/sante-go-amont.sh) (releases, commits sur 90 jours et domaines des adresses, SECURITY.md, Scorecard) ; clé de signature rattachée par une **seconde source** ([`asc-cle-predictions.md`](../../07d-deb-go126/resultats/asc-cle-predictions.md) : « signature valide, clé non attribuée » si aucune source ne la rattache) | 07d |

## Hôtes et règles (à l'accord nommé)

**Quatre hôtes**, en GET anonyme (et HEAD pour R4), en https seulement :

- `nodejs.org` (R1, R3, R4, R5) ;
- `raw.githubusercontent.com` (R2, R7, R8, R11) ;
- `api.github.com` (R6, R9, R10), **anonyme**, sans `gh` ni jeton : `gh`, sans `GITHUB_TOKEN`, prendrait les identifiants enregistrés et les requêtes partiraient sous le compte GitHub du propriétaire ; il n'est **pas** employé. Limite anonyme de l'API : 60 requêtes par heure, N1 en fait 12 au plus ;
- `api.securityscorecards.dev` (R12).

Règles de [`u24-sante.sh`](../u24-sante.sh) (fonction `lire`) : curl **sans `-L`**, une redirection suivie au plus et seulement vers le même hôte ; **arrêt** de l'étape réseau sur 5xx ou 000 (pas de reprise sans accord) ; corps des réponses non 200 gardés dans le cache, jamais dans git. `User-Agent` générique, sans nom ni adresse.

## Requêtes

« vX » désigne la dernière version de chaque ligne **candidate**, calculée hors réseau à partir de R1 et R2 : ligne LTS dont la date du jour tombe entre le début LTS et la fin de vie déclarés (R2), avec une release de moins de 183 jours (R1). Au plus 3 candidates sont relevées (les 3 dont la fin de vie est la plus lointaine) ; s'il y en a plus, le nombre est écrit.

| # | Requête | Contrôle | Ce qu'on lit |
|---|---|---|---|
| R1 | `nodejs.org/dist/index.json` | JSON valide ; **non signé** (dates seulement) ; sha256 noté | par ligne majeure : dernière version et sa date, nom LTS ou non, nombre de releases marquées `security` sur 12 mois |
| R2 | `raw.githubusercontent.com/nodejs/Release/main/schedule.json` | JSON valide ; **non signé**, branche mobile (sha256 noté) | par ligne : `start`, `lts`, `maintenance`, `end` |
| R3 | `nodejs.org/dist/vX/SHASUMS256.txt.asc` (par candidate) | texte signé en clair ; `gpgv` sur un trousseau **vide** d'abord : identifiant du signataire (`ERRSIG`, `NO_PUBKEY`) | présence d'une ligne `node-vX-linux-x64.tar.xz` et son sha256 (préfixe seulement dans le journal) |
| R4 | `HEAD nodejs.org/dist/vX/node-vX-linux-x64.tar.xz` (par candidate) | code 200, **aucun corps** | `Content-Length` |
| R5 | `nodejs.org/dist/vX/` (par candidate, liste du dossier) | — | noms des fichiers dont le nom contient `asc`, `sig`, `intoto`, `sigstore`, `provenance` ou `sbom` (forme de la signature, présence d'une provenance) |
| R6 | `api.github.com/repos/nodejs/release-keys/contents/keys` | JSON valide | noms des fichiers de clés ; celui (ou ceux) dont le nom finit par l'identifiant lu en R3 ; `download_url` sur `raw.githubusercontent.com` exigé |
| R7 | le `download_url` de R6, par signataire distinct (3 au plus) | clé importée dans un trousseau neuf (`gpg --homedir` explicite), puis `gpgv --keyring` explicite sur R3 | `VALIDSIG` et l'empreinte primaire ; jamais GOODSIG ni uid |
| R8 | `raw.githubusercontent.com/nodejs/node/vX/README.md` (par candidate, **au tag**) | — | **seconde source** : l'empreinte de R7 y figure-t-elle (compte de lignes, sans le texte : le README nomme des personnes) |
| R9 | `api.github.com/repos/nodejs/node/commits?since=<J-90>&per_page=100`, 10 pages au plus | JSON valide | nombre de commits (plafond 1 000), nombre d'auteurs distincts, domaines des adresses de commit (comptes ; domaines à moins de 3 commits non écrits) |
| R10 | `api.github.com/repos/nodejs/node/contents/SECURITY.md` | — | code HTTP seulement |
| R11 | `raw.githubusercontent.com/nodejs/node/vX/CONTRIBUTING.md` (ligne retenue seulement) | — | mentions de « Certificate of Origin » et de « CLA » (comptes) |
| R12 | `api.securityscorecards.dev/projects/github.com/nodejs/node` | JSON valide | score, date, et les contrôles `Maintained`, `Signed-Releases`, `Code-Review`, `Vulnerabilities`, `Security-Policy` |

**Au plus 28 requêtes de premier rang** : R1, R2, R6, R10, R11, R12 (1 chacune) ; R3, R4, R5, R7, R8 (3 chacune au plus) ; R9 (10 au plus). Plus une redirection par requête vers le même hôte.

**Ce que N1 ne fait pas** : aucune archive ni binaire tiré (R4 est un HEAD) ; `keys.openpgp.org` et les autres serveurs de clés ne sont pas interrogés ; les avis de sécurité de nodejs.org ne sont pas lus en texte (seulement le drapeau `security` de R1) ; le délai de correction des CVE n'est pas mesuré.

**Deux étapes**, comme les relevés précédents : `reseau` (seule à faire des requêtes, une fois) et `lecture` (hors réseau, rejouable).

**Données de tiers** : les pages de R9, les clés de R7 et les README de R8 contiennent des noms et des adresses. Ils restent dans le cache (`umask 077`), jamais dans git ni dans le journal : le journal ne porte que des comptes, des domaines, des identifiants de clé et des empreintes.

**Commandes locales** : `gpg --homedir` et `gpgv --homedir --keyring` explicites, `sha256sum`, `jq`, `python3 -I`. Tout sous `~/.cache/supply-chain-poc/16/u24-node/`, **gardé jusqu'à N3** (R3 sert à vérifier l'archive de la ligne choisie). Journaux : `resultats/u24-node-n1-reseau.log` et `resultats/u24-node-n1-lecture.log`. Aucune écriture dans le cluster ni dans Zot.

## Prédictions

| # | Prédiction | Nature |
|---|---|---|
| P1 | toutes les requêtes rendent 200 (R4 compris), aucune redirection hors de son hôte, quatre hôtes joints exactement | attendu |
| P2 | au moins **deux** lignes candidates | extrapolation |
| P3 | la ligne retenue par le critère est la plus récente des lignes LTS au 10/12/2026 | extrapolation |
| P4 | chaque `SHASUMS256.txt.asc` a **un** signataire ; sa clé est dans `release-keys` (R6) **et** son empreinte dans le README au tag (R8) ; `gpgv` rend `VALIDSIG` | extrapolation |
| P5 | l'archive `linux-x64.tar.xz` de la ligne retenue fait entre 20 et 40 Mo (R4) | extrapolation |
| P6 | **aucune provenance** publiée à côté des archives (R5 : sommes et signatures seulement) | extrapolation |
| P7 | Scorecard **≥ 6** ; `Signed-Releases` bas ou sans valeur (les releases GitHub de Node ne portent pas les archives) | extrapolation |
| P8 | au moins 300 commits sur 90 jours ; la majorité des adresses sur des domaines qui ne nomment pas d'employeur (adresses de messagerie publiques ou relais de GitHub) : **employeurs non mesurables** par ce relevé | extrapolation |
| P9 | SECURITY.md présent (200) ; CONTRIBUTING cite le « Certificate of Origin » et **aucun** CLA | extrapolation |
| P10 | rien d'écrit hors de `16/u24-node/` et des deux journaux ; ni `kubectl`, ni VM, ni Zot | attendu |

## Résultat → proposition pour N2 (deux questions, en deux envois)

La ligne et le verdict se posent séparément : la recommandation de la ligne dépend du verdict (un projet « Risqué » n'a pas de ligne à choisir).

| Résultat | Verdict proposé pour Node.js amont | Ligne |
|---|---|---|
| P4 tenue, release ≤ 6 mois, Scorecard ≥ 6, SECURITY.md, P6 tenue | « **À surveiller** » : un critère manque (provenance), comme Go amont (doc 04, ligne 226) | celle du critère, proposée au propriétaire |
| même chose, et une provenance publiée (P6 fausse) | « Sain » à discuter (critère par critère, contributeurs et employeurs compris) | idem |
| P4 : signature valide, mais empreinte absente du README au tag | « signature valide, clé non attribuée » (forme de la 07d) ; verdict « À surveiller » au mieux | la ligne reste candidate ; la limite est écrite dans la question |
| P4 : aucun `VALIDSIG`, ou aucune ligne `linux-x64.tar.xz` dans les sommes | la ligne ne remplit pas le critère ; elle sort des candidates | autre candidate, ou question à part si aucune |
| aucune ligne candidate | aucun verdict proposé : question à part (la sortie « Retirer la cible » redevient à l'ordre du jour) | sans objet |
| un cas « Risqué » réalisé (projet archivé, compromission connue) | « Risqué » : Node amont fermé | sans objet |
| un contrôle de P1 en écart | la requête en écart n'est pas jugée ; les autres le sont, avec la limite | — |

**Inscription au doc 04** : en **additif**, sans ligne insérée (règle consignée le 07/12). L'emplacement sera proposé avec la question du verdict ; candidat lu à sec : la ligne 227 (plan de sortie de bookworm, dont l'additif du 07/12 nomme déjà Node amont comme sortie de nodejs 18).

## Limites écrites d'avance

- **Deux fichiers non signés** : `index.json` (R1) et `schedule.json` (R2) ne servent qu'aux dates. `schedule.json` est lu sur une branche mobile ; son sha256 est noté.
- **Seconde source sur le même hébergeur** : R6, R7 et R8 viennent tous de l'organisation `nodejs` sur GitHub. Elles sont indépendantes de `nodejs.org`, pas de GitHub. Aucun serveur de clés n'est interrogé.
- **Employeurs** : le domaine d'une adresse de commit ne dit pas l'employeur ; le critère « au moins 2 employeurs » risque de rester non établi (P8).
- **Délai des CVE et avis** : non mesurés en N1.
- **Compatibilité avec la glibc de noble** : non mesurée en N1 (N3, sans réseau, par `readelf -d`).

## Estimation

Préparation, script, relecture, lancement et consignation : comprise dans les « environ 4 h » de N1 à N4 du cadrage (sans appui mesuré).
