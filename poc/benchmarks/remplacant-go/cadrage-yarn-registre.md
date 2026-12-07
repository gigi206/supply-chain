# yarn 2+ par le vrai registre : cadrage et prédictions, à sec

Écrit le 2026-12-07 à partir de 11:11:45Z (`date -u`), avant tout code et avant toute mesure nouvelle. Ce chapitre rouvre le
chapitre yarn 2+ validé le 04/12, comme l'a décidé le propriétaire le 06/12 (D2 « Vrai registre »,
[cadrage-binaires-origine.md](cadrage-binaires-origine.md)). Cette décision le plaçait après gomod, sauf avis contraire, et
gomod est clos depuis le 07/12. La référence est Hermeto 0.64.0 : ses sources sont hors git et citées en fichier:ligne.

## 1. Lectures préalables (non prédites)

### Ce que fait Hermeto (le plancher)

- **Registre** : il fixe `npmRegistryServer` seulement si un mandataire est configuré, et y ajoute `npmAlwaysAuth` et
  `npmAuthIdent` quand le mandataire a un identifiant (`yarn/main.py`:355-362). Sinon, yarn suit le `.yarnrc.yml` du projet
  (`npmRegistryServer`, `npmScopes`), ou à défaut son registre par défaut.
- **Réglages fixés** (`yarn/main.py`:342-352) :
  - `checksumBehavior: throw`, `enableImmutableInstalls`, `pnpMode: strict` et `enableStrictSsl` ;
  - `enableTelemetry: false`, `ignorePath` et `unsafeHttpWhitelist` vide ;
  - `enableMirror: false`, `enableScripts: false`, `enableGlobalCache` et `globalFolder` sous `deps/yarn` ;
  - en v4, `enableConstraintsChecks: false` (`yarn/main.py`:366-367).
- **Environnement de yarn** : il n'a que `PATH` et `NODE_USE_SYSTEM_CA=1` (`yarn/utils.py`:29-38). `run_cmd` passe cet
  environnement tel quel à `subprocess.run` (`core/utils.py`:55), sans `HOME` ni variable de mandataire. Pour
  `yarn --version`, s'y ajoutent `COREPACK_ENABLE_DOWNLOAD_PROMPT=0` et `YARN_IGNORE_PATH=true` (`yarn/utils.py`:97-100).
- **Commandes yarn lancées** :
  - `yarn --version` (`yarn/utils.py`:100) ;
  - `yarn info --all --recursive --cache --json`, ou sa forme par espace de travail (`yarn/resolver.py`:205 et 216) ;
  - `yarn install --mode skip-build`, ou `yarn workspaces focus` (`yarn/main.py`:490-492) ;
  - `yarn install --mode update-lockfile`, devDependencies retirées et dans un `globalFolder` temporaire (`yarn/main.py`:390-427),
    pour séparer les paquets de production.
- **Contrôle des zips** : Hermeto n'en fait pas lui-même. Il s'en remet à `checksumBehavior: throw`, et le résolveur vérifie
  seulement qu'un zip existe pour les dépendances `file:` et `https:` (`yarn/resolver.py`:448-456).

### Ce que fait closure aujourd'hui (chapitres du 04/12 et du 06/12)

- **Téléchargement par closure** : chaque archive `npm:` du verrou vient de `registry.npmjs.org` et est contrôlée contre
  l'`integrity` que **le registre** donne (`internal/closure/sources.go`:93-133). Sa preuve est
  `["sha512", "registry", "deferred: yarn.lock checksum"]`. Les paquets de plateforme sans somme dans le verrou passent par le
  complément (`closure.go`:178-190 ; 45 entrées pour Traefik).
- **yarn** n'est lancé que par la façade (`internal/hermeto/yarn.go`), sur une copie jetable, derrière les portes. Il lit
  un registre en boucle locale (`127.0.0.1`, port éphémère) qui ne sert que les archives de `deps/npm`, recontrôlées contre
  `closure.json`. closure recontrôle ensuite chaque zip contre `yarn.lock`.
- **Environnement de yarn** : `PATH`, `COREPACK_*`, `HOME` neuf, `XDG_CONFIG_HOME` et `CI=1`. Les variables `SSL_CERT_FILE`
  et `NODE_*`, les variables de mandataire et les `YARN_*` sont retirées (`yarn.go`, `yarnEnviron`).
- **`closure fetch`** (le cœur, comparé à l'oracle par `diff_fermetures.py`) ne lance pas yarn. Pour `yarn-traefik`, il
  écrit les archives à plat dans `deps/npm`, et `closure env` ne sert pas yarn 2+.

### Sorties existantes, Traefik `webui`, yarn 4.18.0

- **Façade au rejeu 27** (`konflux/yarn/y1/monte/output`) :
  - `deps/npm` a 661 archives et `deps/yarn/cache` 622 zips ;
  - `closure.json` a 661 fichiers, tous des archives `npm/…` ;
  - le SBOM propre de closure (`closure.bom.cdx.json`) donne pour chaque composant yarn le SHA-256 de l'**archive** ;
  - `bom.json` (forme de Hermeto) a 662 `purl` et aucune empreinte, comme celui de Hermeto.
- **Hermeto 0.64.0** (`fermetures/reel/yarn-traefik/hermeto`) : `deps/yarn` seul, avec `cache` (622 zips) et `index`, qui
  n'a que des dossiers (0 fichier). Il n'y a pas de `deps/npm`.
- **Comparaison des zips** (sha256, tri `LC_ALL=C`) : 622 noms communs, et 621 zips égaux octet pour octet. Le 622e,
  `react-icons-npm-5.7.0-…zip`, est celui que le témoin Y3 du banc altère exprès après `generate-env`. Le zip de Hermeto
  a le sha512 de `yarn.lock` (`cc5ae92e…`). Les 3 zips conditionnels sans somme sont donc parmi les égaux : celui que yarn
  fait depuis le vrai registre (Hermeto) et celui qu'il fait depuis l'archive contrôlée par le complément (closure) ne
  diffèrent pas, au moins sur ce cas et à ces dates.
- **Archives servies** par la boucle locale : 619 pour 622 zips. Une explication possible, non vérifiée : 3 zips viennent de
  correctifs intégrés à yarn (`resolve` deux fois et `typescript`), faits depuis le zip de base sans téléchargement. N.
- **Chiffres du verrou** : 47 entrées portent `conditions`. Le `.yarnrc.yml` du projet a 2 clés : `nodeLinker` et
  `enableScripts: false`.

### Bancs qui dépendent de la boucle locale ou de `deps/npm`

- `konflux_yarn.sh` lit la ligne « archives served » du journal (Y1).
- `yarn_canaris.sh` B, `yw_built_formes.sh` et `yw_scripts_deps.sh` lancent yarn seul sous `unshare -rn`, avec
  `registre_banc.py` sur un `deps/npm` de fermeture Traefik. Pour B, c'est celui de la sortie A de la façade.
- `konflux_mandataire.sh` passe `SSL_CERT_FILE` (autorité du banc) à la façade, et `yarnEnviron` le retire. Aujourd'hui yarn
  ne parle qu'à la boucle locale, en http, et seul le téléchargement de closure joint le Nexus de banc.
- `yw_avant.sh` et `yw_apres.sh` (W3) lancent déjà yarn seul sur le registre public de yarn.

## 2. Conception proposée

1. **Portes avant yarn, inchangées** : protocoles de `yarn.lock` (`npm:`, `workspace:`, correctifs intégrés), liste blanche
   de `.yarnrc.yml`, `packageManager` en `yarn@4.x`, porte `dependenciesMeta` sous `workspaces focus`. Les clés de registre
   du projet (`npmRegistryServer`, `npmScopes`, `npmAuth*`) **restent refusées**, alors que Hermeto les suit. C'est un écart
   plus strict, gardé.
2. **Copie jetable, scripts retirés, `HOME` neuf** : inchangé.
3. **Registre**, une seule valeur fixée par closure dans le `.yarnrc.yml` de la copie :
   - le mandataire du type `yarn` quand il y en a un (une URL, même règle que les autres types), avec `npmAlwaysAuth` et
     `npmAuthIdent` dans la copie seulement, jamais au journal, comme Hermeto ;
   - sinon, le registre par défaut de yarn, écrit en clair : `https://registry.yarnpkg.com`.

   Les autres réglages ne changent pas, sauf `unsafeHttpWhitelist`, qui devient vide (comme Hermeto) au lieu de `127.0.0.1`.
4. **Plus de téléchargement d'archives `npm:` par closure pour yarn 2+**, selon DY1. La boucle locale disparaît.
5. **Recontrôle après yarn** : chaque zip de `deps/yarn/cache` contre `yarn.lock`, inchangé pour les 619. Pour les zips
   conditionnels, la règle dépend de DY2.
6. **Autorité de certification** (mandataire de banc, et TLS d'entreprise en général) : comment yarn 4.18 sous node 22.22
   prend une autorité donnée (`httpsCaFilePath` du `.yarnrc.yml`, nommée à tort `caFilePath` au premier jet, `NODE_EXTRA_CA_CERTS`, ou `NODE_USE_SYSTEM_CA=1` avec
   `SSL_CERT_FILE`) n'est pas mesuré. Ce sera mesuré **avant le code** (YR-A ci-dessous), pas laissé en reste comme pour
   gomod.
7. **`--cache`** (`CLOSURE_CACHE`) : pas lu pour yarn 2+, puisque yarn télécharge. C'est la même règle que gomod (choix
   « B » du 07/12), avec une ligne au journal.
8. **Hôtes revus** : la liste d'hôtes de closure ne s'applique pas aux connexions de yarn, comme pour go (GM36). Les hôtes
   réellement joints seront mesurés (YR3, YR7), et l'écart sera nommé.
9. **Commandes yarn** : seulement `--version` et `install --immutable --mode skip-build` (ou `workspaces focus`), comme
   aujourd'hui. Pas de `yarn info` ni d'`update-lockfile` : le SBOM vient du lecteur de closure.

## 3. Décisions qui reviennent au propriétaire

- **DY1, portée et forme de sortie** (la D3 de ce chapitre) :
  - **comme gomod** : yarn télécharge aussi dans `closure fetch`, pas seulement dans la façade. Pour yarn 2+, la fermeture
    devient `deps/yarn/cache` (forme de Hermeto) et `deps/npm` disparaît. Ce qui casse :
    - l'égalité avec l'oracle gelé pour `yarn-traefik`, qui serait comparé à la sortie de Hermeto (622 zips, noms et octets),
      comme go-oras et go-yq ;
    - les empreintes du SBOM propre de closure, qui seraient le sha512 du zip (somme de `yarn.lock` recontrôlée) au lieu du
      SHA-256 de l'archive, et rien de prouvé pour les zips conditionnels sous DY2 « accepter » ;
    - `closure.json`, qui listerait des zips et non plus des archives ;
    - `closure env`, qui devrait alors servir yarn 2+ (les quatre variables de Hermeto) ;
  - **façade seule** : `closure fetch` garde ses archives et l'égalité avec l'oracle. Seule la sortie de la façade change
    (`deps/yarn` seul, forme de Hermeto). Mais le cœur ne suivrait pas la règle « le vrai binaire télécharge ».
- **DY2, zips conditionnels sans somme** (3 sur 622 pour Traefik) : avec le vrai registre, le recontrôle actuel accepte
  n'importe quels octets sous le bon nom de zip. G3 ne tient donc plus pour eux.
  - **accepter**, comme Hermeto : c'est le coût consigné le 06/12. Un registre ou un mandataire peut changer ces 3 paquets
    sans que personne ne le voie ;
  - **refuser** : Traefik serait refusé, et tout projet à paquets de plateforme aussi ;
  - **contrôler contre le complément** : closure télécharge seulement les archives de ces entrées, les contrôle contre le
    complément relu, puis compare leur contenu, fichier par fichier, aux fichiers du zip de yarn. C'est faisable sur le
    papier, mais N : la correspondance entre archive et zip est à mesurer. C'est un contrôle, pas une substitution, mais
    closure retélécharge alors 3 fichiers.

  `supportedArchitectures` est dans la liste blanche, et il change le nombre de ces zips. Sous « accepter », une clé du
  projet ferait entrer plus de paquets non prouvés.

## 4. Mesures avant le code (après les décisions)

- **YR-A, autorité** : yarn 4.18 contre le Nexus de banc (`https://127.0.0.1:18443`), avec chacune des trois voies de la
  section 2.6, puis sans aucune (témoin : refus TLS attendu).
- **YR-B, hôtes** : `strace -f -e trace=connect,execve` et journal du registre, sur `yarn install` sans mandataire. On
  relève les adresses jointes et les noms résolus.
- **YR-C, redirection** : un registre de banc en https qui redirige une archive hors de son préfixe. yarn suit-il ?
- **YR-D, archive conditionnelle altérée** servie par un registre de banc : ce que font yarn et closure.
- **YR-E, liste blanche relue pour le réseau** : `enableHardenedMode` (yarn relit des métadonnées du registre ; avec la
  boucle locale, ces demandes auraient été refusées), `supportedArchitectures`, `packageExtensions`, `enableNetwork`.
- **DY2 « complément »**, si elle est retenue : correspondance entre l'archive et le zip pour les 3 paquets.

## 5. Prédictions

| N° | Prédiction |
|---|---|
| YR1 | Traefik `webui` par konflux-build-cli, sans mandataire : prefetch code 0. Les 622 zips (619 égaux à `yarn.lock`, 3 conditionnels) sont égaux à ceux de Hermeto 0.64.0, noms et octets |
| YR2 | Construction hors réseau inchangée : `yarn install --immutable` avec les quatre variables seules, 426 entrées dans `node_modules` (Y1) |
| YR3 | Hôtes : sans mandataire, yarn ne joint que `registry.yarnpkg.com`, et corepack ne télécharge rien (`COREPACK_ENABLE_NETWORK=0` au banc). C'est une prédiction à falsifier : la même phrase était fausse pour go |
| YR4 | Somme de `yarn.lock` contredite : refus au prefetch, aucun `bom.json` (Y2). Zip du miroir changé après `generate-env` : refus à la construction (Y3) |
| YR5 | Archive altérée servie par un registre de banc pour une entrée **avec** somme : yarn refuse (YN0018), et rien n'entre. Pour une entrée **conditionnelle** : sous « accepter », admise par yarn et par closure (le coût nommé). Sous « complément », refusée par closure |
| YR6 | Canaris : A (prefetch sous `strace`) donne toujours 5 exécutions, toutes de yarn, aucune commande de paquet ni canari. Les témoins B et les portes C sont inchangés |
| YR7 | Y5 s'inverse : sous `unshare -rn`, le prefetch échoue, car yarn a besoin du réseau. C'est le témoin que yarn télécharge bien lui-même. Redirection (YR-C) : yarn la suit. C'est une prédiction, et un écart nommé si elle tient |
| YR8 | Mandataire de banc (`konflux_mandataire.sh`, cas yarn) : yarn joint le Nexus, et le journal du Nexus montre les demandes d'archives de yarn. Il faut la voie d'autorité retenue par YR-A |
| YR9 | Espaces de travail : W1 à W7 et W11 tenus, sans et avec l'option |
| YR10 | Rejeu entier : seules changent les lignes de yarn (archives servies, comparaison de `yarn-traefik` sous DY1 « comme gomod ») ; lecteurs 0 ÉCART, pièce R sinon inchangée |

## 6. Changements du banc prévus

- **B1** `konflux_yarn.sh` : la ligne « archives served » disparaît. On relève les hôtes joints, et on compare les zips à
  ceux de Hermeto (YR1).
- **B2** `yarn_canaris.sh` B, `yw_built_formes.sh` et `yw_scripts_deps.sh` : si `deps/npm` disparaît de la façade, le
  registre de banc lit le `deps/npm` de la fermeture déjà vérifiée `fermetures/reel/yarn-traefik/nous` (lecture seule).
- **B3** `diff_fermetures.py` : sous DY1 « comme gomod », `yarn-traefik` est comparé à `hermeto/deps/yarn/cache`.
- **B4** `konflux_mandataire.sh` : la voie d'autorité retenue par YR-A.
- **B5** : un nouveau `banc/yarn_registre.sh` pour YR-A à YR-E.

Rien n'est poussé, installé ou téléchargé hors des registres de paquets sans accord. Le résultat `built: true` de Hermeto
reste hors git.

## Corrections après relecture du conseiller (relevé `date -u` : 2026-12-07T11:15:16Z), avant les questions

- **Provenance de la sortie de Hermeto** : elle a été faite par `poc/benchmarks/fermetures/reel.py` (l. 103-108), sur
  Hermeto 0.64.0 et yarn 4.18.0. Ce yarn est le `yarn.js` du cache corepack lancé par node 22.22.0 (l. 47-48). L'environnement
  n'avait que `PATH`, `HOME`, `TMPDIR`, `PYTHONDONTWRITEBYTECODE` et `LC_ALL`, sans variable de mandataire. Son `bom.json` date du
  2026-11-26 vers 16:09Z (date du fichier). Le projet n'a pas de clé de registre, donc yarn a pris son registre par défaut :
  c'est une **déduction de lecture**. L'hôte réellement joint n'a pas été tracé : N. « Celui que yarn fait depuis le vrai
  registre » est à lire ainsi.
- **Registre par défaut de yarn** : le `yarn.js` 4.18.0 du banc déclare pour `npmRegistryServer` la valeur par défaut
  `https://registry.yarnpkg.com` (lu dans le fichier).
- **Hermeto suit le `.yarnrc.yml` du projet** : `YarnRc` charge tout le fichier (`yarn/project.py`:55-60) et le réécrit avec
  toutes ses clés (`yarn/project.py`:49-52). `_set_yarnrc_configuration` ne remplace `npmRegistryServer` que s'il y a un
  mandataire. Les clés de registre du projet restent donc lues par yarn.
- **Les 42 archives en plus** (661 archives contre 619 servies, 45 entrées du complément contre 3 zips conditionnels) : relevé
  sur la sortie du rejeu 27, ce sont 42 paquets de plateforme des **autres architectures** (rolldown 14, unrs-resolver 18,
  lightningcss 10). closure les télécharge et les contrôle par le complément, et yarn ne les met pas dans son cache. Les 3
  zips de `-patch-` (`resolve` deux fois et `typescript`) existent bien : 622 zips, c'est 619 archives servies plus 3
  correctifs.

  **Conséquence oubliée dans DY1** : sous « comme gomod » (et pour la façade sous « façade seule »), ces 42 composants
  restent dans le SBOM, lus dans le verrou, mais sans fichier ni preuve dans la fermeture. Hermeto a aussi 662 `purl`.
- **Empreintes de `bom.json`** : la phrase « aucune empreinte, comme celui de Hermeto » est fausse pour la façade. Au rejeu 27,
  le `bom.json` de la façade était en SPDX (`KBC_PD_SBOM_FORMAT=spdx`) et portait 661 `checksums`, le SHA-256 de l'archive
  (relu sur `react-icons` : `303a6555…`). Celui de Hermeto, en CycloneDX, n'a aucune empreinte. Le banc des vrais projets
  le disait déjà : `resultats/reel-7.log`, l. 90, « hermeto seul 0 … nous seuls 661 ».
- **« Façade seule »** : « seule la sortie de la façade change » est trop court. Ce qui change dans la façade :
  - ses fichiers (plus de `deps/npm`) ;
  - son `closure.json`, qui n'a plus d'archives yarn ;
  - les empreintes de ses deux SBOM (661 SHA-256 d'archives, remplacés par le sha512 des zips ou par rien).
- **Choix de session, à valider** (comme `--cache` pour gomod) :
  - section 2.3, registre fixé : `registry.yarnpkg.com` au lieu de `registry.npmjs.org`, où closure télécharge aujourd'hui ;
  - section 2.7, `--cache` non lu pour yarn 2+ ;
  - section 2.8, liste d'hôtes de closure contournée par yarn.
- **YR-A et YR-E** n'ont pas encore de prédiction. Elles seront écrites après les décisions, avant toute mesure.

### Prédiction YR0, avant une mesure en lecture seule (fichiers déjà présents)

Pour les 3 paquets conditionnels de l'architecture du banc (`@rolldown/binding-linux-x64-gnu` 1.2.15,
`@unrs/resolver-binding-linux-x64-gnu` 1.11.1, `lightningcss-linux-x64-gnu` 1.33.0), on compare :
- l'archive de closure (rejeu 27, `deps/npm`), d'abord recontrôlée contre le sha512 du complément ;
- et le zip de Hermeto (`fermetures/reel/yarn-traefik/hermeto/deps/yarn/cache`).

**YR0** : les fichiers ordinaires de l'archive sous `package/` et ceux du zip sous `node_modules/<nom>/` forment le même
ensemble de chemins, avec le même contenu octet pour octet. Dates, droits et entrées de dossiers peuvent différer. Si YR0
tient, l'option DY2 « contrôler contre le complément » est mesurée faisable sur ce cas, et sur ce cas seulement.

### Mesure YR0 (2026-12-07T11:16:15Z, `banc/yarn_conditionnels.py`, lecture seule)

**YR0 tenue.** Pour chacun des 3 paquets :
- le sha512 de l'archive de closure est égal à celui du complément ;
- l'archive et le zip ont les mêmes chemins de fichiers (3, 3 et 4), et aucun fichier du zip n'est hors de
  `node_modules/<nom>/` ;
- les contenus sont égaux octet pour octet.

L'option DY2 « contrôler contre le complément » est donc faisable **sur ce cas**. Ce n'est pas mesuré pour un paquet à liens
symboliques, ni pour un paquet dont yarn réécrirait un fichier, ni sur un zip fait par la façade elle-même depuis le registre.
Ce dernier point viendra avec YR1.

## Additif avant les questions (seconde relecture du conseiller)

- **Règle d'aujourd'hui pour les entrées conditionnelles** : le lecteur marque une entrée `conditions` sans `checksum` avec
  « no digest, conditional package » (`internal/lockfiles/yarn.go`:835-837). Sans complément, closure la refuse
  (`internal/closure/closure.go`:191-195). **Les 45 entrées doivent donc toutes être dans le complément relu**, même les 42
  que yarn ne met pas dans son cache.
- **Ce que chaque option de DY2 fait au complément** :
  - **accepter** : le complément ne sert plus. La preuve au premier usage que le projet a aujourd'hui disparaît pour les 45,
    pas seulement la somme absente du verrou ;
  - **refuser** : le complément ne sert plus, et Traefik est refusé ;
  - **complément** : le complément reste exigé pour les 45, comme aujourd'hui. closure télécharge seulement les archives des
    zips conditionnels que yarn a écrits (3 sur le banc), les contrôle contre le complément, puis compare leur contenu au zip.
- **Choix de session, à valider avec ceux de la section 2** : sous « complément », les 3 archives retéléchargées ne restent
  pas dans la sortie. La preuve est écrite dans `closure.json`, et la sortie garde la forme de Hermeto. Les 42 archives des
  autres architectures ne sont plus téléchargées.
- **Règle d'échec de la comparaison** : tout ce qu'elle ne peut pas lire fait refuser, jamais passer. Cela couvre un lien
  symbolique ou un membre non ordinaire, un nom en double dans l'archive ou dans le zip, un fichier hors de
  `node_modules/<nom>/`, un chemin présent d'un seul côté et un contenu différent. Le script de mesure
  `banc/yarn_conditionnels.py` laisserait passer un nom en double, et il ne sert pas de modèle au code.
- **Prix concret** : les 3 paquets sont des **liaisons natives** (rolldown, unrs-resolver, lightningcss), c'est-à-dire du
  code machine chargé par node pendant la construction.

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-07T11:19:59Z)

- **DY1** : « Comme gomod (Recommandé) ». yarn télécharge aussi dans `closure fetch`. Pour yarn 2+, la fermeture devient
  `deps/yarn/cache`, et `yarn-traefik` est comparé à la sortie de Hermeto. Le prix accepté est celui de la question :
  - `closure.json` et les empreintes du SBOM passent au sha512 des zips ;
  - les 42 composants des autres architectures restent dans le SBOM sans fichier ni preuve ;
  - `closure env` doit servir yarn 2+.
- **DY2** : « Complément (Recommandé) ». Le complément reste exigé pour les entrées conditionnelles. closure retélécharge
  les archives des zips conditionnels écrits par yarn, les contrôle contre le complément et compare leur contenu au zip. Tout
  ce qui ne se lit pas fait refuser.
- **Encore à valider avant le code** (choix de session, après YR-A à YR-E) :
  - le registre fixé ;
  - `--cache` non lu ;
  - la liste d'hôtes contournée ;
  - le sort des 3 archives retéléchargées, absentes de la sortie et prouvées dans `closure.json` ;
  - la voie d'autorité retenue par YR-A.

**Correction** : la clé d'autorité de yarn 4.18 est `httpsCaFilePath`, pas `caFilePath` (lu dans le `yarn.js` du banc :
« Path to file containing one or multiple Certificate Authority signing certificates »). Le binaire node 22.22.0 contient les
chaînes `NODE_USE_SYSTEM_CA`, `use-system-ca` et `NODE_EXTRA_CA_CERTS`.

## Prédictions des mesures avant le code (écrites avant toute mesure)

Banc : yarn 4.18.0 seul, avec les réglages de `runYarn`, sur une copie de Traefik `webui`. Le registre de banc est en https
sur `127.0.0.1`, avec une autorité de banc créée pour l'occasion, et sert le `deps/npm` déjà vérifié de
`fermetures/reel/yarn-traefik/nous` (lecture seule). Le vrai registre n'est joint que pour YR-B et YR-E.

| N° | Prédiction |
|---|---|
| YR-A0 | Sans aucune autorité donnée : yarn échoue sur une erreur de certificat, et aucun zip n'est écrit |
| YR-A1 | `httpsCaFilePath` dans le `.yarnrc.yml` de la copie : install code 0, 622 zips |
| YR-A2 | `NODE_EXTRA_CA_CERTS` : install code 0 |
| YR-A3 | `NODE_USE_SYSTEM_CA=1` avec `SSL_CERT_FILE` : code 0. C'est la prédiction la moins sûre, car l'effet de `SSL_CERT_FILE` sur le magasin système de node n'est pas lu |
| YR-B | Vrai registre, sans mandataire : les seuls noms résolus sont `registry.yarnpkg.com`, et les seules connexions hors boucle locale vont sur le port 443 de ses adresses. corepack ne joint rien. 622 zips, égaux à ceux de Hermeto (noms et octets) |
| YR-C | Le registre de banc renvoie une archive par une redirection 302 vers un autre port de `127.0.0.1`, hors de son préfixe : yarn suit la redirection, et l'install passe |
| YR-D1 | Archive altérée pour une entrée **avec** somme (`react-icons`) : yarn refuse (YN0018), code non nul |
| YR-D2 | Archive altérée pour une entrée **conditionnelle** (`lightningcss-linux-x64-gnu`, un fichier changé, archive refaite) : yarn l'accepte, code 0. Le zip diffère de celui de Hermeto, et la comparaison de DY2 le verrait (`banc/yarn_conditionnels.py` adapté au zip de la mesure) |
| YR-E1 | `enableHardenedMode: true` dans le projet, vrai registre : yarn demande aussi les métadonnées des paquets (`/<nom>`), et l'install passe. Sur le registre de banc, qui ne sert que des archives, elle échoue |
| YR-E2 | `supportedArchitectures` élargi à `darwin` : yarn met en cache plus de zips conditionnels que 3 |
| YR-E3 | `packageExtensions` qui ajoute une dépendance : refus sous `--immutable` (le verrou devrait changer, YN0028) |

## Mesures YR-A à YR-E (2026-12-07T11:22:15Z à 11:25:08Z, `banc/yarn_registre.sh` sur `a8ec7167`, journal `resultats/yarn-registre-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| YR-A0 | échec de certificat, aucun zip | conforme : code 1, « RequestError: unable to verify the first certificate », 0 zip |
| YR-A1 | `httpsCaFilePath` : code 0, 622 zips | conforme |
| YR-A2 | `NODE_EXTRA_CA_CERTS` : code 0 | conforme, 622 zips |
| YR-A3 | `NODE_USE_SYSTEM_CA=1` avec `SSL_CERT_FILE` : code 0 (peu sûr) | conforme, 622 zips. Le registre de banc a servi 1 857 archives sur A1 à A3, soit 3 × 619, sans aucun refus |
| YR-B | seul nom résolu `registry.yarnpkg.com`, connexions sur le port 443 de ses adresses, rien de corepack, 622 zips égaux à Hermeto | conforme, voir ci-dessous |
| YR-C | redirection 302 hors du préfixe : yarn la suit | conforme : code 0, 622 zips, une 302, et le second registre a servi `react-icons` |
| YR-D1 | archive altérée avec somme : YN0018 | conforme : code 1, YN0018 sur `react-icons@npm:5.7.0`, 621 zips laissés dans le dossier global de la mesure |
| YR-D2 | archive conditionnelle altérée : yarn l'accepte, et la comparaison verrait l'écart | conforme : code 0, 622 zips ; face au zip de Hermeto, mêmes chemins, et un seul contenu différent, `node_modules/lightningcss-linux-x64-gnu/LICENSE` (le fichier altéré) |
| YR-E1 | `enableHardenedMode` : demande des métadonnées ; échec sur le banc, succès sur le vrai registre | conforme : sur le banc, code 1 (YN0035 « Package not found ») après 46 demandes hors archives (`/chart.js`…) ; sur le vrai registre, code 0, 622 zips, seul nom `registry.yarnpkg.com`. Les chemins demandés au vrai registre ne sont pas visibles (TLS) |
| YR-E2 | `supportedArchitectures` élargi : plus de 3 zips conditionnels | conforme : 632 zips, dont 12 de plateforme |
| YR-E3 | `packageExtensions` : YN0028 | conforme : code 1, YN0028 (`+"left-pad@npm:1.3.0"`), 0 zip |

**Détail de YR-B** (trace `connect,sendto,sendmmsg,execve`) :
- **Nom** : le seul nom demandé au résolveur est `registry.yarnpkg.com`. Les envois DNS vont à `127.0.0.53:53` (32).
- **Connexions sur le port 443** : 6 en IPv4 et 32 en IPv6. Toutes vont à des adresses que `getent ahosts registry.yarnpkg.com`
  rend (relu à 11:25:25Z) : `104.16.0-11.34` et `2606:4700::6810:22` à `b22`.
- **Connexions sur le port 0** : 384 en IPv4 et 384 en IPv6, vers les mêmes adresses. Ce sont sans doute les sondes de tri
  d'adresses de `getaddrinfo`, qui n'envoient rien. Le type de socket n'a pas été tracé : c'est une interprétation.
- **Socket local** : deux connexions à `/var/run/nscd/socket`.
- **Exécutions** : 3, toutes de corepack, du lanceur yarn et de node. Aucune pour un paquet.
- **Zips** : les 622 sont égaux à ceux de Hermeto, noms et octets. Cela confirme sur la mesure ce que la section 1 déduisait.

**Conséquences pour la conception** :
- Les trois voies d'autorité marchent avec yarn 4.18.0 et node 22.22.0.
- YR-C confirme l'écart à nommer : yarn suit une redirection hors du préfixe du registre ou du mandataire, comme go (GM36).
- YR-D2 montre que, sans la comparaison de DY2, une liaison native altérée entrerait sans bruit. La comparaison la voit, sur
  le zip fait par yarn lui-même.
- `enableHardenedMode` et `supportedArchitectures`, admis par la liste blanche, changent ce que yarn demande ou met en cache.
  `packageExtensions` est arrêté par `--immutable`.

## Relecture du conseiller après YR-A à YR-E, et prédictions complémentaires (écrites à 2026-12-07T11:28:09Z, avant mesure)

- **YR-B devient reproductible** : le relevé des hôtes du journal n'imprimait que les 8 premières connexions, toutes sur le
  port 0. Le détail du port 443 venait d'une recherche faite à la main. `banc/yarn_hotes.py` groupe maintenant par port et
  teste chaque adresse contre celles que rend `getaddrinfo` pour l'hôte attendu. `yarn_registre.sh` l'appelle. Rejoué sur les
  traces B, E1 et E3 (`resultats/yarn-registre-1-hotes.txt`) :
  - le seul nom est `registry.yarnpkg.com`, et aucune adresse n'est hors de cet hôte ;
  - port 443 : 38, 53 et 1 connexions ;
  - envois DNS vers la boucle locale ;
  - deux tentatives sur `/var/run/nscd/socket`.
- **Port 0 mesuré** : `strace -e trace=socket,connect getent ahosts registry.yarnpkg.com` ouvre des sockets
  `SOCK_DGRAM` et fait 12 + 12 `connect` sur le port 0, puis des `AF_UNSPEC`. Ce sont les sondes de tri d'adresses de
  `getaddrinfo`. YR-B est **conforme**.
- **corepack** : « corepack ne joint rien » tient parce que le banc pose `COREPACK_ENABLE_NETWORK=0`. closure transmet les
  `COREPACK_*` de l'appelant, donc les hôtes de corepack sont N dans le choix d'hôtes.
- **Voies d'autorité** : « les trois marchent » n'a été mesuré que contre le registre de banc. Prédictions
  (`banc/yarn_autorite.sh`) :

| N° | Prédiction |
|---|---|
| YR-A4 | `httpsCaFilePath` (autorité de banc) contre le **vrai** registre : échec de certificat. La clé **remplace** les racines de node, elle ne s'y ajoute pas |
| YR-A5 | `NODE_EXTRA_CA_CERTS` contre le vrai registre : code 0. La variable **ajoute** aux racines |
| YR-A6 | `NODE_USE_SYSTEM_CA=1` avec `SSL_CERT_FILE` contre le vrai registre : code 0 |
| YR-A7 | `SSL_CERT_FILE` seul contre le registre de banc : échec. node l'ignore sans le magasin système |
| YR-A8 | `NODE_USE_SYSTEM_CA=1` seul contre le registre de banc : échec. L'autorité de banc n'est pas dans le magasin du système |
| YR-C2 | Avec `npmAlwaysAuth` et `npmAuthIdent` de banc (valeur jamais journalisée), et la redirection de YR-C vers un autre port : le premier registre reçoit `Authorization`, le second ne la reçoit pas. C'est une prédiction peu sûre |

## Mesures YR-A4 à YR-A8 et YR-C2 (2026-12-07T11:28:29Z à 11:29:33Z, `banc/yarn_autorite.sh` sur `5ed48336`, journal `resultats/yarn-autorite-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| YR-A4 | `httpsCaFilePath` contre le vrai registre : échec, la clé remplace les racines | conforme : code 1, « unable to get local issuer certificate », 0 zip |
| YR-A5 | `NODE_EXTRA_CA_CERTS` contre le vrai registre : code 0 | conforme, 622 zips |
| YR-A6 | `NODE_USE_SYSTEM_CA=1` avec `SSL_CERT_FILE` contre le vrai registre : code 0 | conforme, 622 zips |
| YR-A7 | `SSL_CERT_FILE` seul contre le banc : échec | conforme : code 1, « unable to verify the first certificate » |
| YR-A8 | `NODE_USE_SYSTEM_CA=1` seul contre le banc : échec | conforme : code 1, même erreur |
| YR-C2 | `Authorization` au premier registre, pas au second | conforme : 618 archives et la 302 avec `Authorization` au premier registre, et la demande suivie au second registre (autre port) sans `Authorization`. La valeur de banc n'apparaît dans aucun journal (vérifié) |

**Lecture** :
- `httpsCaFilePath` **remplace** les racines de node. Elle ne convient que si tout passe par un mandataire signé par cette
  autorité.
- `NODE_EXTRA_CA_CERTS` **ajoute** une autorité.
- `NODE_USE_SYSTEM_CA=1`, la valeur que pose Hermeto (`yarn/utils.py`:36), lit le magasin du système. Avec `SSL_CERT_FILE`, il
  y prend le fichier nommé, **en plus** des racines de node : A6 joint le vrai registre, et A3 le banc. Sans
  `SSL_CERT_FILE`, l'autorité de banc n'est pas vue (A8). `SSL_CERT_FILE` seul ne fait rien (A7).
- yarn ne renvoie pas l'identifiant du registre à une autre origine après une redirection, au moins quand c'est un autre
  port du même hôte. Le cas d'un autre nom d'hôte n'est pas mesuré.

Le dossier du banc (`yr-autorite`) est effacé, ainsi que celui de YR-A à YR-E (`yr-mesures`), après relecture de leurs
traces. Les journaux sont dans `resultats/`.

## Ce que croit le client Go de closure (lu avant la question d'autorité)

Avec `SSL_CERT_FILE`, Go 1.24.7 (`crypto/x509/root_unix.go`, `loadSystemRoots`) lit ce fichier **à la place** de ses fichiers
par défaut. Il lit **en plus** les dossiers du système (`certDirectories` de `root_linux.go`, dont `/etc/ssl/certs`), sauf si
`SSL_CERT_DIR` les remplace. Il n'a pas de racines propres. Pour les téléchargements de closure, l'ensemble de confiance est donc
« le fichier nommé, plus les dossiers du système ».

- `NODE_USE_SYSTEM_CA=1` avec `SSL_CERT_FILE` donne à yarn les racines de node, le magasin du système et le fichier nommé (A3,
  A6). C'est l'ensemble le plus proche de celui de closure. Que node lise aussi les dossiers du système dans ce mode est N.
- `NODE_EXTRA_CA_CERTS` donne à yarn les racines de node et le fichier, sans le magasin du système. Une autorité posée
  seulement dans le magasin de l'image serait vue par closure (Go) et pas par yarn.

Restes, comme pour gomod : `SSL_CERT_DIR`, `HTTPS_PROXY` et `NO_PROXY` ne sont pas transmis.

## Décisions du propriétaire sur les choix de session (relevé `date -u` juste après les réponses : 2026-12-07T11:33:04Z)

- **Autorité** : « Magasin système (Recommandé) ». yarn reçoit `NODE_USE_SYSTEM_CA=1`, comme dans Hermeto, et le
  `SSL_CERT_FILE` de l'appelant quand il est posé, comme go.
- **Réseau** : « Je valide (Recommandé) ». Quatre choix sont validés :
  - le registre est fixé : le mandataire du type quand il y en a un, sinon `https://registry.yarnpkg.com` ;
  - `--cache` n'est pas lu pour yarn 2+ ;
  - la liste d'hôtes de closure est contournée par yarn, et la redirection suivie est un écart nommé ;
  - les archives conditionnelles sont retéléchargées par le client de closure, depuis le même registre ou mandataire que
    yarn.
- **Sortie et liste blanche** : « Je valide (Recommandé) ». Trois choix sont validés :
  - les archives retéléchargées sont jetées, et leur preuve va dans `closure.json` ;
  - les 42 paquets des autres architectures restent dans le SBOM, sans empreinte ;
  - `enableHardenedMode` et `supportedArchitectures` restent admis.

## Conception du code (à sec, avant le code)

1. **Déplacement dans le cœur** : un fichier `internal/closure/yarn.go` reçoit, sans changement de règle, ce qui est
   aujourd'hui dans `internal/hermeto/yarn.go` :
   - les portes (`yarnGates`, `readYarnLock`, `builtMeta`, liste blanche) ;
   - la copie jetable (`copyTree`) et le retrait des scripts (`stripScripts`) ;
   - la commande (`yarnArgs`).
   
   La façade garde un appel aux portes avant tout téléchargement. Le registre en boucle locale (`yarnRegistry`) et
   `runYarn` de la façade disparaissent.
2. **`Fetch`** :
   - les portes de chaque paquet yarn 2+ passent avant tout téléchargement, comme dans la façade aujourd'hui ;
   - les entrées `npm` de forme zip yarn et de source `registry` ne sont plus téléchargées par closure. La règle du
     complément reste : une entrée conditionnelle sans complément est refusée comme aujourd'hui (`closure.go`:191-195). Avec
     complément, elle garde sa forme, et le complément prend la place de ses empreintes ;
   - après ces téléchargements, `yarnDownloads` lance yarn pour chaque paquet yarn 2+, comme `goDownloads` lance go.
3. **yarn** :
   - il tourne sur la copie jetable, avec `HOME` neuf et `globalFolder` sous `<sortie>/tmp-yarn/<n>`, effacé après ;
   - le `.yarnrc.yml` est réécrit avec les réglages d'aujourd'hui. `npmRegistryServer` vaut `Options.YarnRegistry` (le
     mandataire), sinon `https://registry.yarnpkg.com`, et `unsafeHttpWhitelist` est vide ;
   - son environnement a `PATH`, `COREPACK_*`, `HOME`, `XDG_CONFIG_HOME` et `CI=1`, comme aujourd'hui, plus
     `NODE_USE_SYSTEM_CA=1` et le `SSL_CERT_FILE` de l'appelant s'il est posé ;
   - la commande est `--version` (contre `packageManager`), puis `install --immutable --mode skip-build` ou
     `workspaces focus`.
4. **Contrôle de chaque zip** du cache de yarn, avant d'entrer :
   - **sha512 égal à une somme de `yarn.lock`** : écrit par `f.Write` sous `yarn/cache/<nom du zip>`, avec la preuve
     `["sha512", "yarn.lock"]`. Son URL est l'archive du registre fixé (adresse canonique, comme pour les autres types sous
     mandataire), et ses `purl` sont ceux des entrées de cette somme ;
   - **zip d'une entrée conditionnelle** (préfixe du nom) : closure télécharge l'archive par son client sans cache
     (`Options.YarnNet`, mandataire compris, liste d'hôtes revue). Il la contrôle contre le sha512 du complément, puis compare
     son contenu au zip (point 5). Le zip est écrit avec la preuve `["sha512", "supplement", "contents equal to the archive"]`,
     et l'archive est jetée ;
   - **autre zip** : refus, rien n'entre.
5. **Comparaison archive et zip**, stricte. C'est un refus pour :
   - un membre de l'archive qui n'est ni fichier ordinaire ni dossier, ou hors de `package/` ;
   - un nom en double dans l'archive ou dans le zip ;
   - une entrée du zip qui n'est pas un fichier ordinaire ou un dossier (lien symbolique compris), ou hors de
     `node_modules/<nom>/` ;
   - un chemin présent d'un seul côté, ou un contenu différent.
6. **Entrées sans zip** :
   - une entrée conditionnelle (complément contrôlé, mais yarn ne l'a pas mise en cache) reste dans le SBOM sans fichier ni
     empreinte. Il y en a 42 sur Traefik, nommées au journal comme gomod le fait ;
   - une entrée avec somme sans zip est refusée, sauf si elle est conditionnelle (comme `fsevents`) : elle suit alors la même
     règle que ci-dessus.
7. **SBOM** : l'empreinte d'un composant yarn est le SHA-256 du zip écrit, plus le SHA-512 de `yarn.lock` (la même somme,
   recontrôlée).
8. **`closure env`** : quand la fermeture a des fichiers `yarn/cache`, il pose les quatre variables de Hermeto. Le message
   « yarn 2+ not covered » disparaît. `closure inject` garde son refus pour yarn 2+.
9. **CLI `closure fetch`** : le registre est celui par défaut (sans option), et `--cache` n'est pas lu pour yarn 2+, avec une
   ligne au journal, comme gomod.
10. **Façade** :
    - `Options.YarnRegistry` est la base du mandataire du type `yarn` (même règle d'une URL) ;
    - `Options.YarnNet` est le client mandaté, sans le cache de `CLOSURE_CACHE` ;
    - les identifiants du mandataire restent refusés par la façade (`config.go`:21, konflux-build-cli ne les envoie jamais).
      YR-C2 ne sert donc qu'à la rédaction de l'ADR.

## Changements du banc prévus (avant le code)

- **B1** `konflux_yarn.sh` : la ligne attendue devient celle du contrôle de closure (zips égaux à `yarn.lock`, zips
  conditionnels contrôlés, entrées sans zip). Les zips sont comparés à ceux de Hermeto.
- **B2** `yarn_canaris.sh` B : le registre de banc lit `fermetures/reel/yarn-traefik/nous/deps/npm` au lieu du `deps/npm` de
  la sortie A, qui n'existe plus.
- **B3** `diff_fermetures.py` : `yarn-traefik` est comparé aux zips de `hermeto/deps/yarn/cache` (noms et octets), avec code 0
  et aucun refus, comme go-oras et go-yq.
- **B4** `konflux_mandataire.sh` : le cas yarn doit passer par les captures du Nexus (`npm-proxy`), sous `unshare -rn`. Si une
  demande de yarn manque aux captures, c'est un constat, et la recapture se fait par `nexus_capture.sh`.
- **B5** `yarn_registre.sh` et `yarn_autorite.sh` entrent au rejeu.
- **B6** Un témoin par la façade : une archive conditionnelle altérée servie par un registre de banc en mandataire. yarn et
  closure reçoivent la même archive altérée, et le complément doit faire refuser.

## Prédictions du rejeu (avant le code)

| N° | Prédiction |
|---|---|
| YR1 | Façade, Traefik `webui` par konflux-build-cli, vrai registre : code 0 ; 622 zips égaux à ceux de Hermeto (noms et octets) ; journal « 619 equal to yarn.lock, 3 conditional checked against the supplement, 42 conditional entries without zip » ; pas de `deps/npm` |
| YR2 | Construction hors réseau : `yarn install --immutable`, 426 entrées dans `node_modules` |
| YR4 | Y2 (somme contredite au prefetch) et Y3 (zip changé à la construction) : refus |
| YR6 | Canaris A, B et C comme au rejeu 27. A garde 5 exécutions, toutes de yarn, et aucune de paquet ni de canari |
| YR8 | Mandataire (B4) : le cas yarn passe sous `unshare -rn` par les captures, ou le constat est fait |
| YR9 | Espaces de travail : W1 à W7 et W11 tenus |
| YR10 | Pièce R : seule la ligne `yarn-traefik` change de référence (Hermeto) ; lecteurs 0 ÉCART ; les autres bancs sont inchangés |
| YR11 | Tests unitaires : un témoin par règle de refus du point 5, et chacun refuse |
| YR12 | Témoin B6 : refus par le complément, aucun `bom.json` |
| YR13 | `closure env` sur la sortie de `closure fetch` de Traefik pose les quatre variables, et la construction hors réseau passe avec elles |

## Relecture du conseiller sur la conception, constats et prédictions avant le code

1. **Portes dans le cœur** : `closure fetch` ne passait pas les portes. Il ferme aujourd'hui des projets yarn 2+ que la
   façade refuse : entrées `file`, `git` et `https` en zip yarn (`lockfiles/yarn.go`:800-870), `link:` et `portal:`. Le cœur ne
   contrôle pas non plus `packageManager` (aucune occurrence dans `internal/closure` ni `internal/lockfiles`).
   **Cas du banc qui passent par `closure fetch` sur un verrou yarn 2+** (relevé par recherche dans `banc/`) :
   - `diff_fermetures.py` sur `yarn-traefik` ; son changement de référence est prévu (B3) ;
   - `temoins_suite.py` N-TOFU, Traefik sans complément : les entrées conditionnelles y sont refusées.
   
   Les bancs local-dev-js (`verrous_local_dev_js.sh`, `alterations_local_dev_js.py`) passent par `closure read`, pas par
   `fetch`. `pieces_e.sh` et `local_dev.py` sont en yarn 1. **Aucun résultat validé du banc ne bascule.** C'est une
   capacité du cœur qui disparaît sans cas mesuré : un projet yarn 2+ avec `link:`, `portal:`, `file:`, git ou https serait
   refusé par `closure fetch`, comme il l'est déjà par la façade. C'est posé au propriétaire avec les questions suivantes.

   **Règle ajoutée** : si une entrée d'un paquet yarn 2+ est refusée avant yarn (complément manquant, par exemple), yarn
   n'est pas lancé pour ce paquet. C'est la règle de gomod (`goRefused`). N-TOFU garde ainsi les mêmes refus.
2. **Règle 6 sous `workspaces focus`**, relue sur les sorties du rejeu 27 (`yw-apres`, lecture seule) : sans option, avec
   `["app"]` et avec `["app", "shared"]`, closure télécharge 6, 4 et 4 archives, et yarn met en cache les mêmes 6, 4 et 4
   paquets. Le lecteur restreint déjà ses entrées aux espaces choisis. L'ensemble lu égale celui de yarn **sur ce scénario**.
3. **Ce que yarn lit au-dessus de la copie** : yarn 2+ cherche aussi des `.yarnrc.yml` dans les dossiers parents. closure
   ne pose ni `ignorePath` ni `YARN_IGNORE_PATH`, alors que Hermeto pose les deux. La copie est sous la sortie, dont les
   parents ne sont pas contrôlés. Le `yarn.js` 4.18.0 accepte `YARN_RC_FILENAME` (« The rcFilename settings can only be set
   via … RC_FILENAME »). Prédictions (`banc/yarn_parents.sh`, yarn seul, un parent avec `.yarnrc.yml` qui porte `yarnPath`
   et `plugins` canaris) :

| N° | Prédiction |
|---|---|
| YP0 | Réglages d'aujourd'hui (copie sous un parent piégé) : le canari de `yarnPath` est écrit. **Défaut** du chapitre validé, de la même classe que celui de `go version` |
| YP1 | Avec `YARN_IGNORE_PATH=1` : `yarnPath` est muet, mais le greffon du parent est chargé (canari écrit) |
| YP2 | Avec `YARN_RC_FILENAME` (nom propre à closure, réglages écrits sous ce nom) et `YARN_IGNORE_PATH=1` : aucun canari, et l'install passe (622 zips) |

4. **Empreintes du SBOM des entrées conditionnelles** : `sbom/model.go`:190-196 reprend toutes les empreintes de l'entrée.
   Avec le complément mis à leur place, les 42 porteraient le sha512 de l'archive, alors que « sans empreinte » est validé,
   et les 3 porteraient l'empreinte de l'archive à côté de celle du zip. **Correction de la conception** :
   - les 42 sont complétées sans empreinte ;
   - les 3 ne portent que le SHA-256 du zip écrit ;
   - le complément sert de preuve dans `closure.json`, pas d'empreinte du composant.
5. **Précisions de conception** :
   - **tout ou rien** : tous les zips sont contrôlés avant le premier `f.Write`, comme `controlGoCache` le fait ;
   - **journal** : la fin de la sortie de yarn reste au journal (Y2 cherche `YN0018` dans `kbc.log`) ;
   - **codes** : les refus des portes gardent le code 8 de la façade (`yarn_canaris.sh` C) ;
   - **zips de correctifs** : les 3 zips `-patch-` reçoivent le `purl` du paquet de base, auquel le lecteur rattache le
     correctif (`patchOf`, `lockfiles/yarn.go`:881-885).
6. **Banc** :
   - B3 : `diff_fermetures.py` doit donner à `closure fetch` corepack, node et `COREPACK_HOME` ;
   - B4 : la forme des demandes de yarn (noms à portée) face à `mandataire_banc.py` est à vérifier avant de supposer que les
     captures les servent.

### Mesure YP0 à YP2 (2026-12-07T11:40:46Z à 11:41:01Z, `banc/yarn_parents.sh`, journal `resultats/yarn-parents-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| YP0 | réglages d'aujourd'hui : canari de `yarnPath` écrit | conforme : `yarn --version` ne rend rien (le canari a remplacé yarn), l'install rend le code 0 sans aucun zip, et le canari `yarnpath` est écrit |
| YP1 | `YARN_IGNORE_PATH=1` : greffon du parent chargé | conforme : version 4.18.0, 622 zips, canari `plugin` écrit |
| YP2 | `YARN_RC_FILENAME` et `YARN_IGNORE_PATH=1` : aucun canari, install passe | conforme : version 4.18.0, 622 zips, aucun canari |

**Défaut du chapitre yarn 2+ validé le 04/12.** La façade place sa copie sous `<sortie>/.closure-yarn/src`. Un `.yarnrc.yml`
posé dans un dossier parent de la sortie est lu par yarn : son `yarnPath` est exécuté, et ses greffons sont chargés. Les
portes ne lisent que le `.yarnrc.yml` du projet. C'est la même classe que le défaut de `go version` : l'outil dépend de ce qui
entoure l'appel.

Ce qu'on n'a pas mesuré :
- dans Konflux, les parents de la sortie (`/var/workdir/cachi2/output` d'après le banc konflux-build-cli) ne sont pas les
  sources, et qui peut y écrire n'est pas mesuré ;
- Hermeto pose `ignorePath` (`yarn/main.py`:347), mais ce qu'il fait d'un greffon d'un parent n'est pas mesuré.

Le défaut n'est pas présenté comme une faille.

**Correction, intégrée à la conception** : yarn reçoit `YARN_IGNORE_PATH=1` et `YARN_RC_FILENAME=<nom propre à closure>`.
Ses réglages sont écrits sous ce nom dans la copie, et le `.yarnrc.yml` du projet est retiré de la copie après lecture par les
portes. Un témoin de banc (YP0 contre YP2) entre au rejeu.

## Décision du propriétaire sur les portes du cœur (relevé `date -u` juste après la réponse : 2026-12-07T12:00:35Z)

« Refuser (Recommandé) » : `closure fetch` applique les portes de la façade. Un projet yarn 2+ qu'elles refusent est refusé
avant toute exécution de yarn. Le cœur et la façade n'ont qu'un chemin, toujours par le vrai yarn.

## Seconde relecture avant le code : compléments et prédictions (avant mesure)

- **N-TOFU** (`temoins_suite.py`, l. 111-116) compare le code de sortie (2 pour l'oracle comme pour closure), les listes de
  refus (`purl` et début de raison, toutes « conditional ») et l'intégrité des sources. Avec la règle « yarn n'est pas lancé si
  une entrée du paquet est refusée », et **sans refus ajouté** dans ce cas, la ligne est prédite inchangée. closure n'écrit pas
  les quelque 616 autres archives, mais le témoin ne compare pas les fichiers.
- **Échec de yarn** (yarn ou corepack absent, version différente de `packageManager`, install en échec) : c'est un refus
  inscrit sur le `purl` principal du paquet, comme gomod pour `FindGo`. La fin de la sortie de yarn va au journal.
- **Témoin de bout en bout de la comparaison de DY2** : B6 refuse par le complément, et passerait même si la comparaison ne
  faisait rien. On ajoute **B7** : le registre de banc, en mandataire, sert l'archive altérée à yarn seul (reconnu à son
  `User-Agent`) et l'archive d'origine au client de closure. Seule la comparaison peut alors refuser.
- **Règle ajoutée** : exactement un zip par entrée conditionnelle qui en a un. Deux zips de même préfixe font refuser.
- **Fichiers du projet hors des portes**, lus dans le code :
  - yarn 4.18.0 a pour `injectEnvironmentFiles` la valeur par défaut `[".env.yarn?"]` (« List of all the environment files
    that Yarn should inject inside the process when it starts ») ;
  - corepack 0.34.0 (celui de node 22.22.0) lit `.corepack.env` à côté du `package.json` qui porte `packageManager`. Il n'en
    garde que les clés `COREPACK_*`, et l'environnement de l'appelant l'emporte (`corepack.cjs`, l. 22654-22673). Seul
    `COREPACK_ENV_FILE=0` le coupe.

| N° | Prédiction (`banc/yarn_projet.sh`) |
|---|---|
| YF0 | Façade du rejeu 27 (binaire `b5bbbb4a`), sortie sous un parent piégé (`yarnPath` et `plugins` canaris) : le canari `yarnpath` est écrit, puis la façade refuse (version vide contre 4.18.0), code non nul. Le défaut YP0 tient donc pour le binaire validé |
| YP3 | Réglages YP2, plus un `package.json` et un `yarn.lock` dans le parent : aucun effet, 622 zips |
| YE0 | Réglages YP2, `.env.yarn` du projet avec `YARN_NPM_REGISTRY_SERVER` vers un second registre de banc : yarn le suit, et le second registre sert les archives |
| YE1 | Même cas, avec `injectEnvironmentFiles: []` dans les réglages de closure : le second registre ne reçoit rien |
| YC0 | `.corepack.env` du projet avec `COREPACK_HOME` vers le cache du banc, l'appelant sans `COREPACK_HOME` et avec `COREPACK_ENABLE_NETWORK=0` : corepack suit le fichier, et yarn 4.18.0 se lance |
| YC1 | Même cas avec `COREPACK_ENV_FILE=0` : le fichier est ignoré, et corepack échoue (réseau coupé, cache vide) |
| YS | Forme des demandes de yarn pour un nom à portée, relevée au journal du registre de banc (pour B4) |

### Mesures YF0, YP3, YE, YC et YS (2026-12-07T12:05:07Z à 12:08:06Z, `banc/yarn_projet.sh` et `banc/yarn_envyarn.sh`, journaux `resultats/yarn-projet-1.txt`, `resultats/yarn-envyarn-1.txt`)

Le premier passage de `yarn_projet.sh` (`resultats/yarn-projet-0.txt`) avait un compte de demandes faux (journal absent lu par
`grep -c … || echo 0`, qui donnait deux lignes). YF0 y était déjà tenue. Le script a été corrigé, puis rejoué en entier.

| N° | Prédit | Mesuré |
|---|---|---|
| YF0 | façade validée sous un parent piégé : canari `yarnpath` écrit, puis refus | **conforme** : binaire `b5bbbb4a` du rejeu 27, code 5, canari `yarnpath` écrit, aucun `bom.json`, « yarn: version "", packageManager pins 4.18.0 ». Le défaut YP0 tient pour le binaire validé : le code du parent s'exécute **avant** le refus |
| YP3 | parent avec `package.json` et `yarn.lock`, réglages YP2 : aucun effet | conforme : 622 zips, 619 demandes au registre fixé, aucun canari |
| YE0 | `.env.yarn` avec `YARN_NPM_REGISTRY_SERVER` vers le second registre : yarn le suit | **non conforme** : le second registre ne reçoit rien, et les 619 demandes vont au registre fixé |
| YE1 | avec `injectEnvironmentFiles: []` : rien au second registre | conforme, mais sans valeur de témoin, puisque YE0 ne le joint pas non plus |
| YE2 (ajoutée) | — | `.env.yarn` **est chargé** : il sert à l'interpolation `${…}` des réglages (`npmRegistryServer` vaut `https://127.0.0.1:18472` par `PORTVAR`), mais sa variable `YARN_NPM_REGISTRY_SERVER` ne remplace pas un réglage écrit. Avec `injectEnvironmentFiles: []`, il n'est plus chargé (valeur par défaut `1`) |
| YC0 | `.corepack.env` avec `COREPACK_HOME`, l'appelant sans `COREPACK_HOME` : corepack suit le fichier | conforme : code 0, 622 zips |
| YC1 | avec `COREPACK_ENV_FILE=0` : fichier ignoré, échec | conforme : code 1, aucune demande |
| YS | forme des demandes à portée | `/@adobe%2fcss-tools/-/css-tools-4.4.2.tgz` : la barre de la portée est encodée en `%2f`, comme le décodait la boucle locale |

**Conséquences pour la conception** :
- l'environnement de yarn reçoit en plus `COREPACK_ENV_FILE=0`. Sans lui, un `.corepack.env` du projet pose toute clé
  `COREPACK_*` que l'appelant ne pose pas : cache, registre et clés d'intégrité de corepack ;
- les réglages de closure ajoutent `injectEnvironmentFiles: []`. L'effet mesuré de `.env.yarn` se limite à l'interpolation et
  à l'environnement des processus fils, et il n'y a pas de fils sous `--mode skip-build`. On le coupe quand même, faute de
  mesure sur les autres chemins ;
- pour B4, le mandataire de banc doit servir `%2f` dans les noms à portée. Les captures de Nexus sont à relire pour cette
  forme.

## Code écrit (`0eacace4`) et premiers essais

- **Code** : `internal/closure/yarn.go` (déplacé de la façade et complété), `Fetch`, `closure env` (famille `yarn`), lecture des
  licences dans les zips (`licenses.go`), façade réduite aux codes de sortie et aux variables de Hermeto. Les tests unitaires
  passent : un témoin par règle de refus de la comparaison (13 cas, chacun vérifié sur le texte de sa règle), l'environnement,
  les réglages, le contrôle du cache (7 refus) et les licences des zips.
- **Essai `closure fetch`** (2026-12-07T12:14:51Z à 12:15:04Z, Traefik, vrai registre, corepack du banc) :
  - code 0, 622 fichiers, 662 composants, 1 413 arêtes et 0 refus ;
  - journal « yarn cache: 619 zips equal to yarn.lock, 3 conditional checked against the supplement » et « 42 conditional
    entries without zip » ;
  - les 622 zips sont égaux à ceux de Hermeto, noms et octets. `deps/` ne contient que `yarn/cache`, et le dossier
    temporaire est effacé ;
  - SBOM : 616 composants avec SHA-256 et SHA-512, 3 conditionnels avec le seul SHA-256 du zip, 43 sans empreinte (les 42 et
    la racine) ;
  - **licences** : égales à celles du SBOM propre de la façade au rejeu 27 pour 620 composants. Les 42 paquets des autres
    architectures **perdent leur licence**, puisque aucun fichier n'est lu. C'est une conséquence de « sans fichier », non
    nommée dans la question : elle le sera dans les verdicts.
- **B3** (`diff_fermetures.py yarn-traefik`, 12:16:21Z à 12:16:55Z) : « .zip 622 (mêmes noms et octets) ; refus 0 ; fichiers hors
  de yarn/ 0 », bilan 1/1.
- **B4** : le mandataire de banc rejoue les captures **sans décoder** le chemin. Les noms à portée de yarn
  (`@adobe%2fcss-tools`) ne correspondent pas aux captures, faites par le client de closure (`@adobe/css-tools`). Il faut une
  recapture par le vrai Nexus (`nexus_capture.sh`), qui montrera aussi si Nexus accepte `%2f`.

### Prédictions des témoins par la façade (`banc/yarn_temoins.sh`, avant lancement)

| N° | Prédiction |
|---|---|
| B8 | Registre de banc en mandataire, sans altération : code 0 ; 622 zips égaux à ceux de Hermeto ; 619 demandes de yarn et 3 du client de closure (les archives conditionnelles) |
| B6 | Archive de `lightningcss-linux-x64-gnu` altérée pour tous : refus « the archive differs from the supplement », aucun `bom.json` |
| B7 | Même archive altérée pour yarn seul : refus par la comparaison (« LICENSE: content differs … »), aucun `bom.json` |
| YP4 | Façade nouvelle, sortie sous un parent piégé, vrai registre : code 0, aucun canari, 622 zips |

### Mesure des témoins par la façade (2026-12-07T12:19:44Z à 12:20:44Z, `banc/yarn_temoins.sh`, journal `resultats/yarn-temoins-1.txt`)

**Premier passage invalide** (12:18:10Z, `resultats/yarn-temoins-0.txt`). Le registre de banc reconnaissait yarn à un
`User-Agent` commençant par `yarn/`. Mais yarn 4.18.0 envoie celui de sa bibliothèque HTTP,
`got (https://github.com/sindresorhus/got)`, relevé au journal sur 619 demandes. Le client de closure envoie `closure`
(`network.go`:113), sur 3 demandes. B7 n'avait donc rien remplacé et passait (code 0). Le registre de banc sert désormais
l'archive altérée à tout client sauf `closure`, et le passage a été refait en entier.

| N° | Prédit | Mesuré |
|---|---|---|
| B8 | code 0, 622 zips égaux à Hermeto, 619 demandes de yarn et 3 de closure | conforme : code 0, liste des 622 empreintes identique à celle de Hermeto (`7930080e…`), 619 et 3 demandes |
| B6 | refus « the archive differs from the supplement », aucun `bom.json` | conforme : code 5, « refused pkg:npm/traefik-proxy-dashboard@0.1.0: yarn: lightningcss-linux-x64-gnu-npm-1.33.0-…zip: the archive differs from the supplement » |
| B7 | refus par la comparaison seule, aucun `bom.json` | conforme : code 5, « … LICENSE: content differs between the archive and the zip ». Une seule archive remplacée, celle servie à yarn |
| YP4 | façade nouvelle sous un parent piégé : code 0, aucun canari | conforme : code 0, aucun canari, 622 zips |

### B4 : recapture par le vrai Nexus (prédictions avant lancement)

Comme au chapitre gomod (B6 du 07/12), les captures actuelles sont gardées sous `nexus/captures-avant-yarn-20261207`, avec
leur manifeste. `nexus_capture.sh` est rejoué avec la façade nouvelle (binaire de l'essai, construit sur `0eacace4`) et Nexus
3.94.0 lancé par son digest (image déjà présente, aucun conteneur ni volume avant). Le conteneur et son volume sont retirés
après.

| N° | Prédiction |
|---|---|
| NX1 | Cas yarn : code 0. yarn demande ses 619 archives à Nexus sous la forme `%2f` des noms à portée, et Nexus les sert (200). Le client de closure demande les 3 archives conditionnelles |
| NX2 | Les six autres projets et les marques Z3 face à Hermeto sont inchangés par rapport à la capture du 07/12 08:29Z, aux champs `created` et `modified` de Nexus près |
| NX3 | `konflux_mandataire.sh` (rejeu) : le cas yarn passe sous `unshare -rn` sur les nouvelles captures, et la mesure est égale à la base hors marques |

**Premier passage de B4 en échec, défaut du banc** (2026-12-07T12:21:29Z à 12:23:14Z, journal `resultats/nexus-capture-yarn-0.txt`).
`nexus_banc.py` a reçu un 401 de Nexus. Le fichier `nexus/admin.secret`, écrit à la recapture du chapitre gomod, avait survécu
au retrait du volume de ce Nexus, et le nouveau Nexus avait un autre mot de passe. `nexus_capture.sh` n'a pas arrêté pour
autant, car `| tail -1 || exit 1` ne voit que le code de `tail`. Les sept projets ont alors été capturés sur un Nexus non
configuré : toutes les demandes ont rendu 404, et tous les prefetch le code 1. Le manifeste a été réécrit.

Remise en état :
- manifeste restauré depuis git ;
- fausses captures, conteneur, volume et mot de passe périmé effacés.

Correction du banc : `nexus_capture.sh` s'arrête si la configuration de Nexus échoue, et refuse un `admin.secret` présent sans
le volume. NX1 à NX3 restent à mesurer.

**YR13 mesurée** (2026-12-07T12:22:07Z à 12:23:31Z, `yarn_temoins.sh` rejoué avec le bloc YR13, binaire de l'essai) : B8, B6,
B7 et YP4 comme ci-dessus. `closure fetch` rend le code 0 (622 fichiers, 0 refus). `closure env` pose
`YARN_ENABLE_GLOBAL_CACHE='false'`, `YARN_ENABLE_IMMUTABLE_CACHE='false'`, `YARN_ENABLE_MIRROR='true'` et
`YARN_GLOBAL_FOLDER='<sortie>/deps/yarn'`. La construction sous `unshare -rn`, avec `closure.env` seul, rend le code 0 avec
426 entrées dans `node_modules`. **Conforme.**

### Recapture B4 (2026-12-07T12:24:29Z à 12:27:37Z, `nexus_capture.sh` corrigé, journal `resultats/nexus-capture-yarn-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| NX1 | yarn : code 0, archives à portée en `%2f` servies par Nexus | conforme : code 0, 622 demandes en 200 (619 de yarn, 3 de closure). 186 dossiers `@…%2f…` dans les captures de `npm-proxy`, et 190 demandes en `%2f` au journal. **Le vrai Nexus 3.94.0 accepte la forme de yarn** |
| NX2 | autres projets et marques Z3 inchangés | conforme : à la ligne yarn près (1 277 demandes avant, quand closure téléchargeait les 661 archives et leurs métadonnées), le journal est identique à celui de la capture de 08:29Z, Z3 compris |

Captures : 3 842 fichiers, 737 Mo, manifeste `banc/nexus-captures.sha256` réécrit. Les anciennes captures sont sous
`nexus/captures-avant-yarn-20261207`, avec leur manifeste. Le conteneur `closure-nexus`, son volume et le mot de passe gardé
sont retirés. NX3 sera mesurée au rejeu.

## Relecture du conseiller après le rejeu 28 : le nom fixe des réglages (prédictions avant mesure)

La correction de YP0 repose sur `YARN_RC_FILENAME=.closure-yarnrc.yml`, un nom **fixe**, écrit dans les sources de closure.
yarn cherche ce nom dans les dossiers parents comme il cherchait `.yarnrc.yml`, et YP1 a montré qu'un greffon du parent se
charge même sous `YARN_IGNORE_PATH`. Aucun contrôle de `closure fetch` ni de la façade ne refuse une sortie placée dans les
sources (recherche dans `internal/closure/fetch.go`, `internal/hermeto/fetch.go`, `cli.go` et `cmd/closure/fetch.go`).

| N° | Prédiction |
|---|---|
| YP5 | yarn seul, réglages YP2, avec un parent qui porte `.closure-yarnrc.yml` (greffon canari) : le canari est écrit. La correction de YP0 ne tient donc pas contre un parent qui connaît le nom |
| YP6 | `closure fetch` (binaire du rejeu 28) sur Traefik, avec la sortie **dans** les sources et un `.closure-yarnrc.yml` à greffon canari posé à la racine des sources : la sortie est acceptée et le canari est écrit. Le projet lui-même fournit alors le parent |

### Mesure YP5 et YP6 (2026-12-07T13:21:13Z à 13:21:38Z, `banc/yarn_nom.sh`, journal `resultats/yarn-nom-1.txt`)

Le premier passage (13:20:58Z, `resultats/yarn-nom-0.txt`) n'a pas joué YP6 : le banc ne créait pas son dossier. Corrigé, puis
rejoué en entier.

| N° | Prédit | Mesuré |
|---|---|---|
| YP5 | parent avec `.closure-yarnrc.yml` à greffon canari : canari écrit | **conforme** : code 0, 622 zips, canari `plugin` écrit |
| YP6 | sortie dans les sources, `.closure-yarnrc.yml` posé à la racine des sources : sortie acceptée, canari écrit | **conforme** : binaire `ccf1d2bc` du rejeu 28, code 0, 0 refus, canari `plugin` écrit |

**La correction de YP0 ne tient pas.** Avec un nom fixe, un parent qui connaît ce nom charge son greffon. Quand la sortie est
dans les sources, c'est le projet lui-même qui fournit ce parent : du code du projet s'exécute au prefetch. Les verdicts du
rejeu 28 qui disent le défaut corrigé sont faux sur ce point. Le chapitre n'a pas été validé.

**Correction** : le nom des réglages est tiré au hasard à chaque lancement de yarn (`.closure-yarnrc-<32 hex>.yml`, aléa
cryptographique). Aucun parent ne peut le porter d'avance.

**Autres retouches de la même relecture** :
- **code de sortie** : une erreur des portes levée dans `Fetch` (lien symbolique dans le paquet, par exemple) garde le code 8
  de la façade ;
- **ordre** : les portes de yarn 2+ passent avant `Read` et toute demande d'index (pip), comme le dit le commentaire ;
- **témoin de `--cache`** : B9, comme B8 avec `CLOSURE_CACHE` qui contient les archives conditionnelles. Le client de closure
  doit quand même faire ses 3 demandes.

| N° | Prédiction (après correction, rejeu 29) |
|---|---|
| YP7 | YP6 avec le binaire corrigé : code 0, aucun canari |
| B9 | B8 avec `CLOSURE_CACHE` garni des 3 archives conditionnelles : code 0, toujours 3 demandes du client de closure au registre de banc |
| YS8 | Lien symbolique dans le paquet yarn, par la façade : code 8, avant tout lancement de yarn |
